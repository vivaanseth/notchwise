// SPDX-License-Identifier: GPL-3.0-or-later
// Ported from VoiceOS Clone (System/HotkeyMonitor.swift) into Vorssaint + VoiceOS.

import AppKit
import ApplicationServices
import CoreGraphics
import IOKit.hidsystem

/// Watches modifier keys (and an optional custom shortcut) system-wide:
/// - hold fn (or chosen key / custom shortcut) → dictation, double-tap → hands-free
/// - hold right ⌘ (or chosen key) → agent push-to-talk
/// Any other key pressed while a trigger is held cancels it, so normal shortcuts keep working.
final class VOHotkeyMonitor {
    var onDictationStart: (() -> Void)?
    var onDictationStop: (() -> Void)?
    var onDictationCancel: (() -> Void)?
    var onHandsFreeStart: (() -> Void)?
    var onAgentStart: (() -> Void)?
    var onAgentStop: (() -> Void)?
    var onAgentCancel: (() -> Void)?
    var onEscape: (() -> Bool)?    // return true if handled

    private var monitors: [Any] = []
    private var customTap: CFMachPort?
    private var customTapSource: CFRunLoopSource?
    private let settings = VOSettings.shared

    private var dictKeyDown = false
    private var dictKeyCode: UInt16?
    private var dictUsesCustomKey = false
    private var dictStarted = false
    private var dictPressedAt = Date.distantPast
    private var lastDictTapAt = Date.distantPast
    private(set) var handsFree = false
    private var dictTimer: DispatchWorkItem?

    private var agentKeyDown = false
    private var agentKeyCode: UInt16?
    private var agentStarted = false
    private var agentTimer: DispatchWorkItem?

    deinit {
        stop()
    }

    func start() {
        stop()
        if let g = NSEvent.addGlobalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp], handler: { [weak self] e in self?.handle(e) }) {
            monitors.append(g)
        }
        if let l = NSEvent.addLocalMonitorForEvents(matching: [.flagsChanged, .keyDown, .keyUp], handler: { [weak self] e in
            if self?.handle(e) == true { return nil }
            return e
        }) {
            monitors.append(l)
        }
        syncCustomShortcutTap()
    }

    func stop() {
        stopCustomTap()
        monitors.forEach { NSEvent.removeMonitor($0) }
        monitors.removeAll()
        dictTimer?.cancel()
        dictTimer = nil
        dictKeyDown = false
        dictKeyCode = nil
        dictUsesCustomKey = false
        dictStarted = false
        agentTimer?.cancel()
        agentTimer = nil
        agentKeyDown = false
        agentKeyCode = nil
        agentStarted = false
    }

    /// Installs or removes the swallowing event tap used when a custom
    /// dictation shortcut is selected, so combinations like ⌥Space don't
    /// also type into the focused app.
    func syncCustomShortcutTap() {
        if dictKeyDown && !handsFree { cancelDictationHold() }
        if agentKeyDown { cancelAgentHold() }
        stopCustomTap()
        guard !monitors.isEmpty,
              dictationTriggerEnabled(),
              settings.dictationTrigger == .custom,
              settings.dictationCustomShortcut != nil,
              AXIsProcessTrusted() else { return }
        let mask = (CGEventMask(1) << CGEventType.keyDown.rawValue)
            | (CGEventMask(1) << CGEventType.keyUp.rawValue)
        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: mask,
            callback: { _, type, event, userInfo in
                guard let userInfo else { return Unmanaged.passUnretained(event) }
                let monitor = Unmanaged<VOHotkeyMonitor>.fromOpaque(userInfo).takeUnretainedValue()
                return monitor.handleCustomTapEvent(type: type, event: event)
            },
            userInfo: refcon
        ) else { return }
        customTap = tap
        let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0)
        customTapSource = source
        CFRunLoopAddSource(CFRunLoopGetMain(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private func stopCustomTap() {
        if let tap = customTap {
            CGEvent.tapEnable(tap: tap, enable: false)
            CFMachPortInvalidate(tap)
        }
        if let source = customTapSource {
            CFRunLoopRemoveSource(CFRunLoopGetMain(), source, .commonModes)
        }
        customTap = nil
        customTapSource = nil
    }

    func endHandsFree() { handsFree = false }

    // MARK: -

    private func handleCustomTapEvent(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap = customTap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }
        guard !ShortcutCapture.isCapturing,
              settings.dictationTrigger == .custom,
              let shortcut = settings.dictationCustomShortcut else {
            return Unmanaged.passUnretained(event)
        }
        let keyCode = UInt16(clamping: event.getIntegerValueField(.keyboardEventKeycode))
        if type == .keyUp {
            if dictKeyDown && dictUsesCustomKey && dictKeyCode == keyCode {
                handleDictationRelease()
                return nil
            }
            return Unmanaged.passUnretained(event)
        }
        guard type == .keyDown else { return Unmanaged.passUnretained(event) }
        guard triggersEnabled() || dictKeyDown || handsFree else {
            return Unmanaged.passUnretained(event)
        }
        let isRepeat = event.getIntegerValueField(.keyboardEventAutorepeat) != 0
        if isRepeat, dictKeyDown && dictUsesCustomKey && dictKeyCode == keyCode {
            return nil
        }
        let mods = GlobalShortcutModifiers(cgFlags: event.flags)
        if !isRepeat && shortcut.matches(keyCode: Int64(keyCode), modifiers: mods) {
            guard dictationTriggerEnabled() || handsFree else { return Unmanaged.passUnretained(event) }
            handleDictationPress(keyCode: keyCode, isCustom: true)
            return nil
        }
        return Unmanaged.passUnretained(event)
    }

    @discardableResult
    private func handle(_ e: NSEvent) -> Bool {
        if ShortcutCapture.isCapturing {
            if dictKeyDown && !handsFree { cancelDictationHold() }
            if agentKeyDown { cancelAgentHold() }
            return false
        }
        if e.type == .keyUp {
            if dictKeyDown && dictUsesCustomKey && e.keyCode == dictKeyCode {
                handleDictationRelease()
                return true
            }
            return false
        }
        if e.type == .keyDown {
            if e.keyCode == 53 { // escape
                if handsFree { handsFree = false; dictStarted = false; dictKeyDown = false; dictKeyCode = nil; dictUsesCustomKey = false; onDictationCancel?(); return true }
                return onEscape?() ?? false
            }
            if settings.dictationTrigger == .custom,
               let shortcut = settings.dictationCustomShortcut,
               triggersEnabled() || dictKeyDown || handsFree {
                let mods = GlobalShortcutModifiers(eventFlags: e.modifierFlags)
                if shortcut.matches(keyCode: Int64(e.keyCode), modifiers: mods) {
                    guard dictationTriggerEnabled() || dictKeyDown || handsFree else { return false }
                    if !e.isARepeat {
                        handleDictationPress(keyCode: e.keyCode, isCustom: true)
                    }
                    return true
                }
            }
            // Another key while holding a trigger → it's a normal shortcut, not voice.
            if dictKeyDown && !(dictUsesCustomKey && e.keyCode == dictKeyCode) { cancelDictationHold() }
            if agentKeyDown { cancelAgentHold() }
            return false
        }
        guard e.type == .flagsChanged else { return false }
        // Off, the keys are the system's again. A press already under way
        // still ends, so nothing is left listening.
        guard triggersEnabled() || dictKeyDown || agentKeyDown || handsFree else { return false }
        handleDictation(e)
        handleAgent(e)
        return false
    }

    /// Whether holding the dictation or assistant key starts listening.
    var triggersEnabled: () -> Bool = { true }
    /// Whether a press of the dictation key may start listening. Off, the
    /// key is the app's again and custom shortcuts pass through.
    var dictationTriggerEnabled: () -> Bool = { true }
    /// Whether a press of the assistant key may start it, read as the key
    /// goes down. A press it refuses is not tracked, so letting go of the
    /// key does nothing either.
    var agentTriggerEnabled: () -> Bool = { true }

    private static func isModifierDown(_ e: NSEvent, keyCode: UInt16, flag: NSEvent.ModifierFlags,
                                       leftMask: Int32, rightMask: Int32) -> Bool {
        let raw = e.modifierFlags.rawValue
        let left = UInt(bitPattern: Int(leftMask))
        let right = UInt(bitPattern: Int(rightMask))
        guard (raw & (left | right)) != 0 else { return e.modifierFlags.contains(flag) }
        switch keyCode {
        case 58, 59, 55, 56: return (raw & left) != 0
        case 61, 62, 54, 60: return (raw & right) != 0
        default: return e.modifierFlags.contains(flag)
        }
    }

    private func isDictationKey(_ e: NSEvent) -> (matches: Bool, down: Bool) {
        // A modifier Vorssaint's Super Key has taken stays Super Key's.
        if VOHotkeyConflicts.superKeyClaims(keyCode: e.keyCode) { return (false, false) }
        switch settings.dictationTrigger {
        case .fn:
            return (e.keyCode == 63 || e.keyCode == 179, e.modifierFlags.contains(.function))
        case .rightOption:
            return (e.keyCode == 61, Self.isModifierDown(e, keyCode: e.keyCode, flag: .option,
                                                         leftMask: NX_DEVICELALTKEYMASK, rightMask: NX_DEVICERALTKEYMASK))
        case .rightControl:
            return (e.keyCode == 62, Self.isModifierDown(e, keyCode: e.keyCode, flag: .control,
                                                         leftMask: NX_DEVICELCTLKEYMASK, rightMask: NX_DEVICERCTLKEYMASK))
        case .custom:
            return (false, false)
        }
    }

    private func isAgentKey(_ e: NSEvent) -> (matches: Bool, down: Bool) {
        if VOHotkeyConflicts.superKeyClaims(keyCode: e.keyCode) { return (false, false) }
        switch settings.agentTrigger {
        case .rightCommand:
            return (e.keyCode == 54, Self.isModifierDown(e, keyCode: e.keyCode, flag: .command,
                                                         leftMask: NX_DEVICELCMDKEYMASK, rightMask: NX_DEVICERCMDKEYMASK))
        case .leftCommand:
            return (e.keyCode == 55, Self.isModifierDown(e, keyCode: e.keyCode, flag: .command,
                                                         leftMask: NX_DEVICELCMDKEYMASK, rightMask: NX_DEVICERCMDKEYMASK))
        case .eitherCommand:
            let matches = e.keyCode == 54 || e.keyCode == 55
            return (matches, matches && Self.isModifierDown(e, keyCode: e.keyCode, flag: .command,
                                                            leftMask: NX_DEVICELCMDKEYMASK, rightMask: NX_DEVICERCMDKEYMASK))
        case .rightOption:
            return (e.keyCode == 61, Self.isModifierDown(e, keyCode: e.keyCode, flag: .option,
                                                         leftMask: NX_DEVICELALTKEYMASK, rightMask: NX_DEVICERALTKEYMASK))
        }
    }

    private func handleDictation(_ e: NSEvent) {
        if dictKeyDown && dictUsesCustomKey { return }
        let k = isDictationKey(e)
        guard k.matches else {
            // Another modifier joined (e.g. fn+⌃): treat as a shortcut.
            if dictKeyDown && !dictStarted { cancelDictationHold() }
            return
        }
        if k.down && !dictKeyDown {
            handleDictationPress(keyCode: e.keyCode, isCustom: false)
        } else if !k.down && dictKeyDown && (dictKeyCode == nil || dictKeyCode == e.keyCode) {
            handleDictationRelease()
        }
    }

    private func handleDictationPress(keyCode: UInt16, isCustom: Bool) {
        if handsFree {
            // A tap while hands-free ends the session.
            handsFree = false
            dictStarted = false
            dictKeyDown = false
            dictKeyCode = nil
            dictUsesCustomKey = false
            onDictationStop?()
            return
        }
        guard dictationTriggerEnabled() else { return }
        dictKeyDown = true
        dictKeyCode = keyCode
        dictUsesCustomKey = isCustom
        dictPressedAt = Date()
        let work = DispatchWorkItem { [weak self] in
            guard let self, self.dictKeyDown else { return }
            self.dictStarted = true
            self.onDictationStart?()
        }
        dictTimer = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.12, execute: work)
    }

    private func handleDictationRelease() {
        dictKeyDown = false
        dictKeyCode = nil
        dictUsesCustomKey = false
        dictTimer?.cancel()
        dictTimer = nil
        let held = Date().timeIntervalSince(dictPressedAt)
        if dictStarted {
            dictStarted = false
            if held < 0.3 {
                onDictationCancel?()
            } else {
                onDictationStop?()
            }
        }
        if held < 0.3 && settings.doubleTapHandsFree {
            if Date().timeIntervalSince(lastDictTapAt) < 0.45 {
                lastDictTapAt = .distantPast
                handsFree = true
                onHandsFreeStart?()
            } else {
                lastDictTapAt = Date()
            }
        }
    }

    private func cancelDictationHold() {
        dictTimer?.cancel()
        dictTimer = nil
        dictKeyDown = false
        dictKeyCode = nil
        dictUsesCustomKey = false
        if dictStarted && !handsFree {
            dictStarted = false
            onDictationCancel?()
        }
    }

    private func handleAgent(_ e: NSEvent) {
        let k = isAgentKey(e)
        guard k.matches else {
            if agentKeyDown { cancelAgentHold() }
            return
        }
        if k.down && !agentKeyDown {
            guard agentTriggerEnabled() else { return }
            agentKeyDown = true
            agentKeyCode = e.keyCode
            let work = DispatchWorkItem { [weak self] in
                guard let self, self.agentKeyDown else { return }
                self.agentStarted = true
                self.onAgentStart?()
            }
            agentTimer = work
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.28, execute: work)
        } else if !k.down && agentKeyDown && (agentKeyCode == nil || agentKeyCode == e.keyCode) {
            agentKeyDown = false
            agentKeyCode = nil
            agentTimer?.cancel()
            agentTimer = nil
            if agentStarted {
                agentStarted = false
                onAgentStop?()
            }
        }
    }

    private func cancelAgentHold() {
        agentTimer?.cancel()
        agentTimer = nil
        agentKeyDown = false
        agentKeyCode = nil
        if agentStarted {
            agentStarted = false
            onAgentCancel?()
        }
    }
}
