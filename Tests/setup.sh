#!/bin/bash
# Exercise the real skill installer in an empty HOME. Never open Installer.
set -euo pipefail
cd "$(dirname "$0")/.."
root=$PWD
testHome=$(mktemp -d /private/tmp/awake-setup-test.XXXXXXXX)
trap 'rm -rf "$testHome"' EXIT
bash -n setup.sh
digest=$(shasum -a 256 setup.sh | cut -d' ' -f1)
grep -Fq "$digest  setup.sh" docs/install.md
if grep -Eq '[0-9a-f]{64}' README.md; then exit 1; fi
cd "$testHome"
mkdir deps
needs_node() {
  local output status=0
  output=$(PATH="$testHome/deps" /bin/bash "$root/setup.sh" 2>&1) || status=$?
  [[ $status == 69 && $output == AWAKE_NEEDS_NODE:* ]]
}
needs_node
ln -s /usr/bin/false deps/node
needs_node
ln -s /usr/bin/true deps/npm
needs_node
# Resolve npm with the caller's cache, then test with isolated agent paths.
bin=$(npm exec --yes --ignore-scripts --prefer-offline --package=skills@1.13.1 -- /usr/bin/which skills)
sed '1,/^node --input-type=module/d; /^main().catch/,$d' "$root/setup.sh" > test.mjs
cat >> test.mjs <<'JS'
import assert from 'node:assert/strict'
assert.equal(os.homedir(),process.cwd())
const realFetch=globalThis.fetch
try {
  globalThis.fetch=async url=>url.endsWith('/start')
    ? Response.redirect('https://example.org/end') : new Response('ok')
  await download('https://example.org/start','sample',1)
  assert.equal(fs.readFileSync('sample','utf8'),'ok')
  globalThis.fetch=async()=>Response.redirect('http://example.org/end')
  await assert.rejects(download('https://example.org/start','bad',1),/HTTPS/)
  globalThis.fetch=async()=>new Response('x',{headers:{'content-length':'52428801'}})
  await assert.rejects(download('https://example.org/start','bad',1),/Unexpected response/)
  globalThis.fetch=async()=>new Response('missing',{status:404})
  await assert.rejects(download('https://example.org/start','bad',1),/Unexpected response/)
  assert(!fs.existsSync('bad'))
} finally { globalThis.fetch=realFetch }
const api=await loadSkills()
const source=process.argv[2]
const targets=api.getSupportedAgents().filter(a=>a.globalSkillsDir)
assert(targets.every(a=>a.globalSkillsDir.startsWith(os.homedir()+'/')))
const file='.agents/skills/awake/SKILL.md'
await installSkill(api,source)
const stamp=fs.statSync(file).mtimeMs
await installSkill(api,source)
assert.equal(fs.statSync(file).mtimeMs,stamp)
fs.appendFileSync(file,'custom')
await assert.rejects(installSkill(api,source),/Preserved existing/)
assert(fs.readFileSync(file,'utf8').endsWith('custom'))
fs.copyFileSync(source+'/SKILL.md',file)
fs.unlinkSync('.claude/skills/awake')
fs.symlinkSync('/somewhere/else','.claude/skills/awake')
await assert.rejects(installSkill(api,source),/Preserved existing/)
assert.equal(fs.readlinkSync('.claude/skills/awake'),'/somewhere/else')
if(process.argv[3]){
  const pkg=path.basename(process.argv[3])
  for(const suffix of ['','.sig','.sha256'])fs.copyFileSync(process.argv[3]+suffix,pkg+suffix)
  const digest='sha256:'+createHash('sha256').update(fs.readFileSync(pkg)).digest('hex')
  verifyPackage(pkg,digest)
  fs.appendFileSync(pkg,'x')
  assert.throws(()=>verifyPackage(pkg,digest),/checksum/)
  const changed=createHash('sha256').update(fs.readFileSync(pkg)).digest('hex')
  fs.writeFileSync(pkg+'.sha256',changed+'  '+pkg+'\n')
  assert.throws(()=>verifyPackage(pkg,'sha256:'+changed),/signature/)
}
log('Passed isolated installation, repeat run, and conflict checks.')
JS
mkdir bin
# Substitute only npm resolution, never the skill implementation.
printf '%s\n' '#!/bin/sh' 'echo "$TEST_BIN"' > bin/npm
chmod +x bin/npm
env -i HOME="$testHome" PATH="$testHome/bin:$PATH" TEST_BIN="$bin" DISABLE_TELEMETRY=1 node test.mjs "$root/Skills/awake" "$@"
