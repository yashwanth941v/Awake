import Foundation

@main struct SkillLink {
  static func main() {
    let args = CommandLine.arguments
    AwakeCLI.installSkill(args[1], home: URL(fileURLWithPath: args[2]),
      source: URL(fileURLWithPath: "Skills/awake"))
  }
}
