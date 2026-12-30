import Foundation
@main struct DisplayProbe {
  static func main() {
    let hold = DisplayHold()
    precondition(hold.update(true) && hold.held)
    precondition(hold.update(true))
    Thread.sleep(forTimeInterval: 3)
    precondition(hold.update(false) && !hold.held)
    precondition(hold.update(false))
    print("Display assertion start, repeat and release passed")
  }
}
