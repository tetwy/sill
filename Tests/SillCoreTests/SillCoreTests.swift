import CoreGraphics
import Foundation
import Testing
@testable import SillCore

@Test func shortcutsNeedExactModifiers() {
    #expect(shortcut(key: KeyCode.e, modifiers: .option) == .openFinder)
    #expect(shortcut(key: KeyCode.d, modifiers: .option) == .showDesktop)
    #expect(shortcut(key: KeyCode.x, modifiers: .command) == .cut)
    #expect(shortcut(key: KeyCode.v, modifiers: .command) == .paste)
    #expect(shortcut(key: KeyCode.e, modifiers: []) == nil)
    #expect(shortcut(key: KeyCode.e, modifiers: [.option, .shift]) == nil)
    #expect(shortcut(key: KeyCode.v, modifiers: [.command, .option]) == nil)
}

@Test func commandTabPicksOneApp() {
    var t = CommandTabTracker()
    let now = Date()
    t.keyDown(KeyCode.tab, command: true)
    let r1 = t.modifiersChanged(command: false, now: now)
    #expect(r1)
    let r2 = t.consume(now: now.addingTimeInterval(0.2))
    #expect(r2)
    let r3 = t.consume(now: now.addingTimeInterval(0.3))
    #expect(!r3)
}

@Test func escapeCancelsCommandTab() {
    var t = CommandTabTracker()
    t.keyDown(KeyCode.tab, command: true)
    t.keyDown(KeyCode.escape, command: true)
    let r4 = t.modifiersChanged(command: false)
    #expect(!r4)
    let r5 = t.consume()
    #expect(!r5)
}

@Test func plainTabAndLateActivationAreIgnored() {
    var t = CommandTabTracker()
    let now = Date()
    t.keyDown(KeyCode.tab, command: false)
    let r6 = t.modifiersChanged(command: false, now: now)
    #expect(!r6)
    t.keyDown(KeyCode.tab, command: true)
    let r7 = t.modifiersChanged(command: false, now: now)
    #expect(r7)
    let r8 = t.consume(now: now.addingTimeInterval(CommandTabTracker.window + 0.1))
    #expect(!r8)
}

@Test func fallbackOnlyServesTheLatestSwitch() {
    var t = CommandTabTracker()
    let now = Date()
    t.keyDown(KeyCode.tab, command: true)
    _ = t.modifiersChanged(command: false, now: now)
    let old = t.generation
    t.keyDown(KeyCode.tab, command: true)
    _ = t.modifiersChanged(command: false, now: now)
    let r9 = t.consume(generation: old, now: now)
    #expect(!r9)
    let r10 = t.consume(generation: t.generation, now: now)
    #expect(r10)
}

@Test func oldExclusionListIsParsed() {
    #expect(ExcludedApps.parse("# note\n com.a.b \n\n#com.c.d\r\ncom.e.f") == ["com.a.b", "com.e.f"])
}

@Test func dragsAreNotClicks() {
    #expect(isClick(from: .zero, to: CGPoint(x: 5, y: 5)))
    #expect(!isClick(from: .zero, to: CGPoint(x: 16, y: 0)))
}
