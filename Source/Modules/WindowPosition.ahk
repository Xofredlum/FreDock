;============================================================
; FreDock - Safe window position memory
;============================================================

DockPositionIsReachable(x, y, w, h, workAreas) {
    if !IsInteger(x) || !IsInteger(y) || w <= 0 || h <= 0
        return false
    try {
        x := Integer(x)
        y := Integer(y)
    } catch {
        return false
    }
    if Abs(x) = 32000 || Abs(y) = 32000
        return false

    ; At least a usable portion of the title bar must be reachable.
    ; Negative screen coordinates are valid on secondary monitors.
    titleHeight := Min(h, 32)
    for area in workAreas {
        visibleWidth := Min(x + w, area.R) - Max(x, area.L)
        visibleTitle := Min(y + titleHeight, area.B) - Max(y, area.T)
        if visibleWidth >= Min(w, 64) && visibleTitle >= Min(titleHeight, 16)
            return true
    }
    return false
}

DockWorkAreas() {
    areas := []
    Loop MonitorGetCount() {
        MonitorGetWorkArea(A_Index, &l, &t, &r, &b)
        areas.Push({ L: l, T: t, R: r, B: b })
    }
    return areas
}

DockWindowRect(guiObj) {
    ; Use screen pixels to match MonitorGetWorkArea.
    rect := Buffer(16, 0)
    if !DllCall("User32\GetWindowRect", "Ptr", guiObj.Hwnd, "Ptr", rect, "Int")
        throw Error("Unable to read FreDock window rectangle.")
    l := NumGet(rect, 0, "Int")
    t := NumGet(rect, 4, "Int")
    return { X: l, Y: t, W: NumGet(rect, 8, "Int") - l, H: NumGet(rect, 12, "Int") - t }
}

RememberDockPosition() {
    global mainGui, snapMode, lastDockPosition

    if snapMode != "None" || !IsObject(mainGui)
        return false

    try {
        hwnd := mainGui.Hwnd
        if DllCall("User32\IsIconic", "Ptr", hwnd, "Int")
            || DllCall("User32\IsZoomed", "Ptr", hwnd, "Int")
            || !DllCall("User32\IsWindowVisible", "Ptr", hwnd, "Int")
            return false

        rect := DockWindowRect(mainGui)
        if DockPositionIsReachable(rect.X, rect.Y, rect.W, rect.H, DockWorkAreas()) {
            lastDockPosition := rect
            return true
        }
    }
    return false
}

RememberDockAfterMove(wParam, lParam, msg, hwnd) {
    global mainGui
    try {
        if IsObject(mainGui) && hwnd = mainGui.Hwnd
            RememberDockPosition()
    }
}

ReadDockPosition() {
    global iniFile
    return { X: IniRead(iniFile, "Window", "X", ""), Y: IniRead(iniFile, "Window", "Y", "") }
}

LastReachableDockPosition(w, h) {
    global lastDockPosition

    areas := DockWorkAreas()
    if IsObject(lastDockPosition) && DockPositionIsReachable(lastDockPosition.X, lastDockPosition.Y, w, h, areas)
        return lastDockPosition

    pos := ReadDockPosition()
    if DockPositionIsReachable(pos.X, pos.Y, w, h, areas)
        return pos
    return { X: "", Y: "" }
}

PositionForIniSave() {
    global mainGui, lastDockPosition, snapMode

    RememberDockPosition()
    ; A snapped window must never replace a remembered free position.
    if snapMode != "None"
        return IsObject(lastDockPosition) ? lastDockPosition : ReadDockPosition()
    try {
        rect := DockWindowRect(mainGui)
        if IsObject(lastDockPosition)
            rect := lastDockPosition
        return LastReachableDockPosition(rect.W, rect.H)
    }
    return ReadDockPosition()
}

ShowPositionedDock() {
    global mainGui, snapMode

    mainGui.Show("AutoSize Hide")
    if snapMode != "None" {
        ApplySnap()
        mainGui.Show()
        return
    }

    rect := DockWindowRect(mainGui)
    pos := LastReachableDockPosition(rect.W, rect.H)
    if pos.X != "" && pos.Y != "" {
        mainGui.Move(Integer(pos.X), Integer(pos.Y))
    } else {
        MonitorGetWorkArea(MonitorGetPrimary(), &l, &t, &r, &b)
        x := l + Max(0, (r - l - rect.W) // 2)
        y := t + Max(0, (b - t - rect.H) // 2)
        mainGui.Move(x, y)
    }

    mainGui.Show()
    RememberDockPosition()
}