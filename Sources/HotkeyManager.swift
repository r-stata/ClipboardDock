import Foundation
import AppKit
import CoreGraphics
import CoreFoundation
import ApplicationServices
import Carbon.HIToolbox

/// 全局快捷键：
///  · ⌘C 后 2 秒内按 ⌘数字  → 把刚复制的内容存入编号槽位
///  · ⌘V 后 2 秒内按 ⌘数字  → 粘贴该编号槽位
///  · ⌘⇧V                   → 纯文本粘贴（去掉富文本格式）
///  · ⌘⇧K                   → 打开悬浮搜索面板
///
/// 说明：槽位组合用 CGEventTap 观察 ⌘C / ⌘V 的「后续数字」。
/// 普通 ⌘C 原样放行；⌘V 只短暂吞掉 140ms 用于消歧，超时立即合成一次 ⌘V，
/// 因此正常复制粘贴不会有可感知的延迟。单独的 ⌘数字 不劫持，浏览器切标签照常。
/// 事件监听跑在独立线程，避免主线程忙时系统超时禁用 tap。
final class HotkeyManager {
    private let synthMarker: Int64 = 778899

    // 数字键 virtual keyCode（ANSI 主键区 + 小键盘）→ 槽位号
    private let digitKeyCodes: [Int64: Int] = [
        18: 1, 19: 2, 20: 3, 21: 4, 23: 5, 22: 6, 26: 7, 28: 8, 25: 9, 29: 0,
        83: 1, 84: 2, 85: 3, 86: 4, 87: 5, 88: 6, 89: 7, 90: 8, 91: 9, 92: 0
    ]

    private let copyKey: Int64 = 8   // C
    private let pasteKey: Int64 = 9  // V
    private let searchKey: Int64 = 40 // K

    /// ⌘C 之后允许按数字存入槽位的时间窗口
    private let assignWindow: TimeInterval = 2.0
    /// 区分「单独 ⌘V」与「⌘V + 数字」的短暂延迟
    private let pasteDisambiguationDelay: TimeInterval = 0.14

    // MARK: - CGEventTap（⌘C / ⌘V / ⌘数字）
    private var tap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var eventThread: Thread?
    private var eventRunLoop: CFRunLoop?
    private let runLoopReady = DispatchSemaphore(value: 0)

    private let stateLock = NSLock()
    private var pendingCopyAt: Date?
    private var pendingPasteIntent = false
    private var pendingPlainPaste: DispatchWorkItem?
    private var swallowedVKeyUp = false

    // MARK: - Carbon（⌘⇧V / ⌘⇧K，无需输入监控权限）
    private let idPlainPaste: UInt32 = 301
    private let idSearch: UInt32 = 302
    private var hotKeyRefs: [EventHotKeyRef] = []
    private var eventHandlerRef: EventHandlerRef?
    private var carbonInstalled = false

    /// AppDelegate 注入
    var onAssignSlot: ((Int) -> Void)?
    var onPasteSlot: ((Int) -> Void)?
    var onPlainTextPaste: (() -> Void)?
    var onOpenSearch: (() -> Void)?

    // MARK: - 事件回调

    private let callback: CGEventTapCallBack = { proxy, type, event, refcon in
        guard let refcon = refcon else { return Unmanaged.passUnretained(event) }
        let me = Unmanaged<HotkeyManager>.fromOpaque(refcon).takeUnretainedValue()
        return me.handle(type: type, event: event)
    }

    private let carbonHandler: EventHandlerUPP = { _, event, userData in
        guard let userData, let event = event else { return OSStatus(eventNotHandledErr) }
        let me = Unmanaged<HotkeyManager>.fromOpaque(userData).takeUnretainedValue()

        var hkID = EventHotKeyID()
        let status = GetEventParameter(event,
                                       EventParamName(kEventParamDirectObject),
                                       EventParamType(typeEventHotKeyID),
                                       nil,
                                       MemoryLayout<EventHotKeyID>.size,
                                       nil,
                                       &hkID)
        guard status == noErr else { return OSStatus(eventNotHandledErr) }
        me.dispatchCarbon(hkID.id)
        return noErr
    }

    /// 返回 false 通常表示未授予「输入监控」权限
    @discardableResult
    func start() -> Bool {
        startCarbonHotkeys()
        return startTap()
    }

    private func startTap() -> Bool {
        let mask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)

        let refcon = Unmanaged.passUnretained(self).toOpaque()
        guard let port = CGEvent.tapCreate(tap: .cgSessionEventTap,
                                           place: .headInsertEventTap,
                                           options: .defaultTap,
                                           eventsOfInterest: mask,
                                           callback: callback,
                                           userInfo: refcon) else {
            return false
        }
        tap = port

        let thread = Thread { [weak self] in
            guard let self else { return }
            let src = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, port, 0)
            self.runLoopSource = src
            let rl = CFRunLoopGetCurrent()
            self.eventRunLoop = rl
            CFRunLoopAddSource(rl, src, .commonModes)
            CGEvent.tapEnable(tap: port, enable: true)
            self.runLoopReady.signal()
            CFRunLoopRun()
        }
        thread.name = "com.clipboarddock.eventtap"
        thread.stackSize = 512 * 1024
        thread.start()
        eventThread = thread
        _ = runLoopReady.wait(timeout: .now() + 1.0)
        return true
    }

    private func startCarbonHotkeys() {
        guard !carbonInstalled else { return }
        let signature: OSType = 0x434C5044 // 'CLPD'
        var eventType = EventTypeSpec(eventClass: OSType(kEventClassKeyboard),
                                      eventKind: UInt32(kEventHotKeyPressed))
        let selfPtr = Unmanaged.passUnretained(self).toOpaque()
        guard InstallEventHandler(GetApplicationEventTarget(),
                                  carbonHandler,
                                  1,
                                  &eventType,
                                  selfPtr,
                                  &eventHandlerRef) == noErr else { return }

        register(keyCode: UInt32(kVK_ANSI_V),
                 modifiers: UInt32(cmdKey | shiftKey),
                 id: idPlainPaste,
                 signature: signature)
        register(keyCode: UInt32(kVK_ANSI_K),
                 modifiers: UInt32(cmdKey | shiftKey),
                 id: idSearch,
                 signature: signature)
        carbonInstalled = true
    }

    private func register(keyCode: UInt32, modifiers: UInt32, id: UInt32, signature: OSType) {
        let hkID = EventHotKeyID(signature: signature, id: id)
        var ref: EventHotKeyRef?
        let status = RegisterEventHotKey(keyCode, modifiers, hkID,
                                         GetApplicationEventTarget(), 0, &ref)
        if status == noErr, let ref {
            hotKeyRefs.append(ref)
        }
    }

    private func dispatchCarbon(_ id: UInt32) {
        if id == idPlainPaste {
            DispatchQueue.main.async { [weak self] in self?.onPlainTextPaste?() }
        } else if id == idSearch {
            DispatchQueue.main.async { [weak self] in self?.onOpenSearch?() }
        }
    }

    // MARK: - 按键处理

    private func handle(type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let tap { CGEvent.tapEnable(tap: tap, enable: true) }
            return Unmanaged.passUnretained(event)
        }

        // 跳过自己合成的 ⌘V，避免递归
        if event.getIntegerValueField(.eventSourceUserData) == synthMarker {
            return Unmanaged.passUnretained(event)
        }

        guard type == .keyDown || type == .keyUp else {
            return Unmanaged.passUnretained(event)
        }

        let key = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags
        let cmd = flags.contains(.maskCommand)
        let plainCmd = cmd
            && !flags.contains(.maskShift)
            && !flags.contains(.maskAlternate)
            && !flags.contains(.maskControl)

        // ⌘C：只记录时间，事件原样放行
        if plainCmd && key == copyKey {
            if type == .keyDown {
                stateLock.lock()
                pendingCopyAt = Date()
                pendingPasteIntent = false
                stateLock.unlock()
            }
            return Unmanaged.passUnretained(event)
        }

        // ⌘V：短暂吞掉做消歧；没有数字跟上来就合成一次普通 ⌘V
        if plainCmd && key == pasteKey {
            if type == .keyDown {
                stateLock.lock()
                pendingCopyAt = nil
                pendingPasteIntent = true
                swallowedVKeyUp = true
                pendingPlainPaste?.cancel()
                let work = DispatchWorkItem { [weak self] in
                    guard let self else { return }
                    self.stateLock.lock()
                    guard self.pendingPasteIntent else {
                        self.stateLock.unlock()
                        return
                    }
                    self.pendingPasteIntent = false
                    self.pendingPlainPaste = nil
                    self.swallowedVKeyUp = false
                    self.stateLock.unlock()
                    self.synthesizePaste()
                }
                pendingPlainPaste = work
                stateLock.unlock()
                DispatchQueue.global().asyncAfter(deadline: .now() + pasteDisambiguationDelay,
                                                  execute: work)
                return nil
            } else {
                stateLock.lock()
                let swallow = swallowedVKeyUp
                swallowedVKeyUp = false
                stateLock.unlock()
                return swallow ? nil : Unmanaged.passUnretained(event)
            }
        }

        // ⌘数字：仅在 ⌘C / ⌘V 的后续窗口内劫持
        if plainCmd && type == .keyDown, let slot = digitKeyCodes[key] {
            stateLock.lock()
            let isAssign: Bool = {
                guard let at = pendingCopyAt else { return false }
                return Date().timeIntervalSince(at) < assignWindow
            }()
            let isPaste = pendingPasteIntent
            stateLock.unlock()

            // 单独按 ⌘数字 不劫持（浏览器切换标签页等仍需使用）
            guard isAssign || isPaste else {
                return Unmanaged.passUnretained(event)
            }

            stateLock.lock()
            pendingCopyAt = nil
            pendingPasteIntent = false
            pendingPlainPaste?.cancel()
            pendingPlainPaste = nil
            swallowedVKeyUp = false
            stateLock.unlock()

            if isAssign {
                DispatchQueue.main.async { [weak self] in self?.onAssignSlot?(slot) }
            } else {
                DispatchQueue.main.async { [weak self] in self?.onPasteSlot?(slot) }
            }
            return nil
        }

        return Unmanaged.passUnretained(event)
    }

    func stop() {
        if let tap { CGEvent.tapEnable(tap: tap, enable: false) }
        if let rl = eventRunLoop, let src = runLoopSource {
            CFRunLoopRemoveSource(rl, src, .commonModes)
            CFRunLoopStop(rl)
        }
        tap = nil
        runLoopSource = nil
        eventRunLoop = nil
        eventThread = nil

        stateLock.lock()
        pendingPlainPaste?.cancel()
        pendingPlainPaste = nil
        pendingCopyAt = nil
        pendingPasteIntent = false
        swallowedVKeyUp = false
        stateLock.unlock()

        for ref in hotKeyRefs { UnregisterEventHotKey(ref) }
        hotKeyRefs.removeAll()
        if let handler = eventHandlerRef {
            RemoveEventHandler(handler)
            eventHandlerRef = nil
        }
        carbonInstalled = false
    }

    /// 合成一次 ⌘V，让前台应用执行粘贴
    func synthesizePaste() {
        guard let source = CGEventSource(stateID: .hidSystemState) else { return }
        let key = CGKeyCode(pasteKey)
        guard let down = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: true),
              let up = CGEvent(keyboardEventSource: source, virtualKey: key, keyDown: false) else { return }
        down.flags = CGEventFlags.maskCommand
        up.flags = CGEventFlags.maskCommand
        down.setIntegerValueField(CGEventField.eventSourceUserData, value: synthMarker)
        up.setIntegerValueField(CGEventField.eventSourceUserData, value: synthMarker)
        down.post(tap: CGEventTapLocation.cghidEventTap)
        up.post(tap: CGEventTapLocation.cghidEventTap)
    }

    static func accessibilityTrusted() -> Bool {
        AXIsProcessTrusted()
    }
}
