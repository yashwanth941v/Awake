#!/bin/bash
# Run from a trusted checkout or verify the install guide's SHA-256 before executing.
set -eu
[[ $EUID != 0 ]] || { echo "Run as the logged-in user without sudo." >&2; exit 1; }
# Detect missing dependencies before parsing the module or downloading anything.
if ! command -v node >/dev/null || ! command -v npm >/dev/null ||
   ! node -e 'var v=process.versions.node.split(".");process.exit(+v[0]>22 || (+v[0]===22 && +v[1]>=20) ? 0 : 1)' 2>/dev/null; then
  echo "AWAKE_NEEDS_NODE: Ask before installing Node.js 22.20+ with npm, then rerun setup." >&2
  exit 69
fi
export DISABLE_TELEMETRY=1
umask 077
work=$(mktemp -d "${TMPDIR:-/tmp}/awake-setup.XXXXXXXX")
trap 'rm -rf "$work"' EXIT
cd "$work"
node --input-type=module - "$@" <<'NODE'
import fs from 'node:fs'
import path from 'node:path'
import os from 'node:os'
import { execFile, execFileSync } from 'node:child_process'
import { promisify } from 'node:util'
import { createHash, verify } from 'node:crypto'
import { pathToFileURL } from 'node:url'
import { setTimeout as sleep } from 'node:timers/promises'

const start = Date.now()
const elapsed = () => ((Date.now() - start) / 1000).toFixed(1)
const log = message => console.log(`[${elapsed()}s] ${message}`)
const requireOK = (ok, message) => { if (!ok) throw Error(message) }
const run = (cmd, ...args) => execFileSync(cmd, args, {
  encoding: 'utf8', timeout: 6000, stdio: ['ignore','pipe','pipe']
}).trim()
const exec = promisify(execFile)
const app = '/Applications/Awake.app'
const cli = '/usr/local/bin/awake'
const helper = 'com.yashwanth.awake.guard'
const repo = 'yashwanth941v/awake'
const skill = app + '/Contents/Resources/Skills/awake'
const publicKey = '-----BEGIN PUBLIC KEY-----\nMCowBQYDK2VwAyEA1cxS+Zsb9gUoz/59HXQsFbSYM9Nq+6V9c0D6fJziRH8=\n-----END PUBLIC KEY-----'
const stat = p => fs.lstatSync(p, {throwIfNoEntry:false})
const lidOpen = () => /"AppleClamshellState" = No/.test(run('/usr/sbin/ioreg','-r','-k','AppleClamshellState','-d','4'))
const info = key => run('/usr/bin/plutil','-extract',key,'raw', app + '/Contents/Info.plist')
const awake = (...args) => JSON.parse(run(cli,...args))

const timing = (label, since) => {
  if (process.env.AWAKE_TIMING === '1') log(label+' '+(Date.now()-since)+'ms')
}

// Try Node's HTTP client first. Keep system curl for networks with different proxy or CA settings.
async function download(url, file, limit) {
  const since = Date.now()
  const maxBytes = 52428800
  try {
    const signal = AbortSignal.timeout(limit * 1000)
    let response
    for (let next = url, hop = 0; hop <= 5; hop++) {
      requireOK(new URL(next).protocol === 'https:', 'Expected HTTPS.')
      response = await fetch(next, {signal, redirect:'manual'})
      if (![301,302,303,307,308].includes(response.status)) break
      await response.body?.cancel()
      next = new URL(response.headers.get('location'),next).href
    }
    requireOK(response.status===200 && Number(response.headers.get('content-length'))<=maxBytes,
      'Unexpected response for '+file)
    const chunks = []
    let size = 0
    for await (const chunk of response.body) {
      size += chunk.length
      requireOK(size<=maxBytes,'Oversized download.')
      chunks.push(chunk)
    }
    fs.writeFileSync(file,Buffer.concat(chunks))
    timing(file,since)
    return
  } catch (error) {
    if (error.name!=='TimeoutError' && !(error instanceof TypeError)) throw error
    log('Retrying '+file+' with curl.')
  }
  await exec('/usr/bin/curl', ['-q','-fsSL','--proto','=https','--proto-redir','=https',
    '--connect-timeout','4','--max-time',String(limit),'--max-filesize',String(maxBytes),
    '-o',file,url], {timeout:(limit+2)*1000})
  timing(file+' (curl)',since)
}

function verifyPackage(pkg, digest) {
  const data = fs.readFileSync(pkg)
  const hash = createHash('sha256').update(data).digest('hex')
  requireOK(digest === 'sha256:' + hash &&
    fs.readFileSync(pkg+'.sha256','utf8').trimEnd() === hash+'  '+pkg, 'Package checksum mismatch.')
  const sig = Buffer.from(fs.readFileSync(pkg+'.sig','utf8').trim(),'base64')
  requireOK(verify(null,data,publicKey,sig), 'Invalid Awake package signature.')
}

async function release() {
  await download('https://api.github.com/repos/'+repo+'/releases/latest','release.json',8)
  const r = JSON.parse(fs.readFileSync('release.json'))
  requireOK(!r.draft && !r.prerelease && r.immutable && /^v\d+\.\d+\.\d+$/.test(r.tag_name),
    'Expected an immutable stable Awake release.')
  const version = r.tag_name.slice(1)
  const pkg = 'Awake-'+version+'-arm64.pkg'
  const base = 'https://github.com/'+repo+'/releases/download/'+r.tag_name+'/'
  async function packageAndAttestation() {
    await download(base+pkg,pkg,35)
    if (!process.env.PATH.split(':').some(dir=>fs.existsSync(path.join(dir,'gh')))) return
    const since = Date.now()
    await exec('gh',['release','verify-asset',r.tag_name,pkg,'--repo',repo],
      {timeout:20000,env:{...process.env,GH_PROMPT_DISABLED:'1'}})
    timing('GitHub attestation',since)
  }
  await Promise.all([packageAndAttestation(),download(base+pkg+'.sig',pkg+'.sig',8),
    download(base+pkg+'.sha256',pkg+'.sha256',8)])
  verifyPackage(pkg,r.assets.find(a=>a.name===pkg)?.digest)
  log('Verified Awake '+version+' package and signature.')
  return {pkg,version}
}

// Resolve the same target directories as the skills CLI, including custom agent homes.
async function loadSkills() {
  const since = Date.now()
  const {stdout} = await exec('npm',['exec','--yes','--ignore-scripts','--prefer-offline',
    '--package=skills@1.13.1','--','/usr/bin/which','skills'], {
    timeout:30000,env:{...process.env,npm_config_fetch_retries:'1',
      npm_config_fetch_timeout:'10000',npm_config_update_notifier:'false'}
  })
  const root = path.dirname(path.dirname(fs.realpathSync(stdout.trim())))
  const meta = JSON.parse(fs.readFileSync(path.join(root,'package.json')))
  requireOK(meta.name==='skills' && meta.version==='1.13.1','Unexpected skills package.')
  const api = await import(pathToFileURL(path.join(root,'dist/index.mjs')))
  timing('Skills dependency',since)
  return api
}

async function installSkill(api, source) {
  const agents = api.getSupportedAgents().filter(a=>a.globalSkillsDir)
  const canonical = path.join(os.homedir(),'.agents/skills/awake')
  const targets = new Set([canonical,...agents.filter(a=>a.id!=='universal')
    .map(a=>path.join(a.globalSkillsDir,'awake'))])
  const names = ['LICENSE','SKILL.md']
  const matches = dir => fs.readdirSync(dir).sort().join('/')===names.join('/') &&
    names.every(n=>stat(path.join(dir,n))?.isFile() &&
      fs.readFileSync(path.join(dir,n)).equals(fs.readFileSync(path.join(source,n))))
  let missing = false
  for (const dir of targets) {
    const item = stat(dir)
    if (!item) { missing=true; continue }
    const link = dir!==canonical && item.isSymbolicLink() &&
      path.resolve(path.dirname(dir),fs.readlinkSync(dir))===canonical
    requireOK(link || (dir===canonical && item.isDirectory() && matches(dir)),
      'Preserved existing skill at '+dir+'. Review it before retrying.')
  }
  if (missing) {
    const result = await api.installSkills(source,{scope:'global',skills:['awake'],
      agents:agents.map(a=>a.id),symlinks:'reject',telemetry:false})
    requireOK(!result.failed.length && !result.skipped.length && result.installed.length===agents.length,
      'Incomplete skill setup. Check '+[...result.failed,...result.skipped].map(x=>x.agent).join(', '))
  }
  for (const dir of targets) requireOK(matches(dir),'Skill verification failed at '+dir)
  log('Verified bundled skill for '+agents.length+' global agent targets.')
}

function installed(version) {
  return info('CFBundleIdentifier')==='com.yashwanth.awake' &&
    info('CFBundleShortVersionString')===version &&
    run('/usr/sbin/pkgutil','--pkg-info','com.yashwanth.awake.pkg').includes('version: '+version+'\n') &&
    /state = running/.test(run('/bin/launchctl','print','system/'+helper)) &&
    awake('--version').version===version && awake('schema').schemaVersion>=2
}

async function main() {
  const check = process.argv[2]==='--check'
  requireOK(process.argv.length===(check?3:2),'Usage: bash setup.sh [--check]')
  requireOK(process.platform==='darwin' && run('/usr/sbin/sysctl','-n','hw.optional.arm64')==='1'
    && parseInt(run('/usr/bin/sw_vers','-productVersion'))>=14,'Requires Apple silicon and macOS 14 or later.')
  const existing = stat(app)
  requireOK(!existing || existing.isDirectory() && info('CFBundleIdentifier')==='com.yashwanth.awake',
    'Unexpected app or link at '+app)
  log(existing && !check ? 'Checking existing Awake installation.' : 'Downloading and verifying Awake…')
  const [api, asset] = await Promise.all([loadSkills(), !existing || check ? release() : null])
  if (check) return log('Download check passed. No app or skills installed.')
  const version = existing ? info('CFBundleShortVersionString') : asset.version
  if (!existing) {
    requireOK(![cli,'/Library/PrivilegedHelperTools/'+helper,'/Library/LaunchDaemons/'+helper+'.plist',
      '/private/var/db/'+helper+'.lease'].some(stat),'Partial installation detected. Review before repair.')
    requireOK(lidOpen() && /SleepDisabled\s+0\b/.test(run('/usr/bin/pmset','-g')),
      'Open the lid and check the existing sleep override before installing.')
    log('Approve Awake in macOS Installer. Keep the lid open.')
    run('/usr/bin/open',path.resolve(asset.pkg))
    const until = Date.now()+180000
    for (;;) {
      try { if (installed(version)) break } catch { /* PackageKit is still installing. */ }
      requireOK(Date.now()<until,'Installation not confirmed. Finish Installer, then rerun setup.')
      await sleep(500)
    }
    log('Installer completed.')
  } else requireOK(installed(version),'Existing app, helper or CLI needs repair. No upgrade attempted.')
  requireOK(lidOpen(),'Open the lid before finishing setup.')
  try { awake('status') } catch {
    let auto
    try { auto=run('/usr/bin/defaults','read','com.yashwanth.awake','auto') } catch {}
    requireOK(!auto || auto==='0','Saved automatic start is enabled. Open Awake yourself, then rerun setup.')
    run('/usr/bin/open','-g',app)
  }
  let status
  for (let i=0;i<12;i++) {
    try { status=awake('config'); if(status.ok) break } catch {}
    await sleep(250)
  }
  requireOK(status?.ok && status.installedVersion===version,'Open Awake and retry. No live app response.')
  requireOK(stat(skill)?.isDirectory() && ['LICENSE','SKILL.md'].every(n=>stat(path.join(skill,n))?.isFile()),
    'Missing or unexpected bundled skill. Review the installed app.')
  await installSkill(api,skill)
  log(`Awake ${version} ready. Session ${status.active?'active':'idle'}, battery cutoff ${status.batteryCutoff}%.`)
}
main().catch(error=>{ console.error('Awake setup: '+error.message); process.exitCode=1 })
NODE
