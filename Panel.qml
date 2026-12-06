import QtQuick
import Quickshell.Io
import qs.Commons
import qs.Commons as Commons
import qs.Ui

// Settings panel: a keyboard-driven panel for common system settings. Every change goes through settings.sh, which
// calls Omarchy's own commands, so updates to Omarchy keep working underneath.
Panel {
  id: root
  moduleName: "io.github.vann06-2005.settings"
  ipcTarget: "io.github.vann06-2005.settings"

  Commons.Translations { id: strings; directory: Qt.resolvedUrl("i18n") }

  readonly property string script: decodeURIComponent(Qt.resolvedUrl("settings.sh").toString().replace(/^file:\/\//, ""))

  readonly property var rows: [
    { key: "mode", type: "choice", options: ["tiling", "desktop"] },
    { section: "look" },
    { key: "animations", type: "toggle" },
    { key: "gaps", type: "toggle" },
    { key: "titlebars", type: "toggle" },
    { key: "corners", type: "choice", options: ["theme", "sharp", "rounded"] },
    { key: "transparency", type: "choice", options: ["opaque", "transparent", "glassy"] },
    { key: "barbg", type: "choice", options: ["opaque", "glassy", "none"] },
    { section: "desktop" },
    { key: "layout", type: "choice", options: ["dwindle", "scrolling", "floating"] },
    { key: "dock", type: "choice", options: ["off", "hidden", "first-app", "always"] },
    { key: "gestures", type: "toggle" },
    { section: "system" },
    { key: "nightlight", type: "toggle" },
    { key: "awake", type: "toggle" },
    { key: "dnd", type: "toggle" },
    { key: "profile", type: "choice", options: ["power-saver", "balanced", "performance"] },
    { key: "battery", type: "toggle" },
    { section: "more" },
    { key: "theme", type: "action", command: "omarchy-shell shell summon omarchy.image-picker '{\"source\":\"themes\"}'" },
    { key: "background", type: "action", command: "omarchy-shell shell summon omarchy.image-picker '{\"source\":\"backgrounds\"}'" },
    { key: "font", type: "action", command: "omarchy-menu summon appearance.font" }
  ]

  property var values: ({})
  property int cursor: 0
  property bool cursorActive: false
  property string pendingKey: ""
  property string errorText: ""

  function isOn(key) { return values[key] === "on" }
  // A row is hidden when this machine can't use it (no battery, no
  // classic.lua for titlebars and gestures, no power-profiles-daemon).
  function rowShown(row) { return row.section !== undefined || values[row.key] !== "na" }

  function moveCursor(dy) {
    var i = cursor
    do { i = (i + dy + rows.length) % rows.length } while (rows[i].section !== undefined || !rowShown(rows[i]))
    cursor = i
  }

  function cycle(row, dir) {
    var opts = row.options
    var idx = opts.indexOf(values[row.key])
    var next = opts[((idx < 0 ? 0 : idx) + dir + opts.length) % opts.length]
    apply(row.key, next)
  }

  function activate(row, dir) {
    if (!row || row.section !== undefined) return
    if (row.type === "toggle") apply(row.key, isOn(row.key) ? "off" : "on")
    else if (row.type === "choice") cycle(row, dir)
    else if (row.type === "action") { actionProc.command = ["bash", "-c", row.command]; actionProc.running = true; root.close() }
  }

  function apply(key, value) {
    if (setProc.running) return
    errorText = ""
    var next = Object.assign({}, values)
    next[key] = value
    values = next
    pendingKey = key
    setProc.command = [root.script, "set", key, value]
    setProc.running = true
  }

  function refresh() { if (!getProc.running) getProc.running = true }

  function parse(raw) {
    var out = {}
    raw.split("\n").forEach(function(line) {
      var eq = line.indexOf("=")
      if (eq > 0) out[line.slice(0, eq)] = line.slice(eq + 1).trim().slice(0, 32)
    })
    if (Object.keys(out).length > 0) values = out
  }

  onOpenedChanged: if (opened) { cursorActive = true; refresh() }

  Process {
    id: getProc
    command: [root.script, "get"]
    stdout: StdioCollector { waitForEnd: true; onStreamFinished: root.parse(text) }
  }

  Process {
    id: setProc
    stderr: StdioCollector { id: setErr; waitForEnd: true }
    onExited: function(exitCode) {
      if (exitCode !== 0) {
        // A mode reports the steps that failed as "failed: key key".
        var m = /failed: ([a-z ]+)/.exec(setErr.text || "")
        var what = m ? m[1].trim().split(" ").map(function(k) { return strings.t(k) }).join(", ")
                     : strings.t(root.pendingKey)
        root.errorText = strings.t("failed").arg(what)
      }
      root.pendingKey = ""
      root.refresh()
    }
  }

  Process { id: actionProc }

  implicitWidth: button.implicitWidth
  implicitHeight: button.implicitHeight

  BarIconButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    text: "\u{F0493}"
    tooltipText: ""
    onPressed: function(b) { root.toggle() }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    focusTarget: panel.loadedContent
    contentWidth: panel.fittedContentWidth(Style.space(360))
    contentHeight: panel.fittedContentHeight(panel.loadedContentHeight)

    content: PanelKeyCatcher {
      anchors.fill: parent
      implicitHeight: column.implicitHeight
      onMoveRequested: function(dx, dy) {
        if (dy !== 0) root.moveCursor(dy)
        else if (dx !== 0) {
          var row = root.rows[root.cursor]
          if (row.type === "choice") root.cycle(row, dx)
          else if (row.type === "toggle") root.apply(row.key, dx > 0 ? "on" : "off")
        }
      }
      onActivateRequested: root.activate(root.rows[root.cursor], 1)
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }

      Column {
        id: column
        anchors.left: parent.left
        anchors.right: parent.right
        anchors.top: parent.top
        spacing: Style.space(6)

        // ---------- Hero ----------
        Item {
          width: parent.width
          implicitHeight: Math.max(heroIcon.implicitHeight, heroLabels.implicitHeight)

          Text {
            id: heroIcon
            textFormat: Text.PlainText
            text: "\u{F0493}"
            color: root.bar.foreground
            font.family: root.bar.fontFamily
            font.pixelSize: Style.font.display
            anchors.left: parent.left
            anchors.verticalCenter: parent.verticalCenter
          }

          Column {
            id: heroLabels
            anchors.left: heroIcon.right
            anchors.leftMargin: Style.heroTitleInset(heroIcon.width)
            anchors.right: parent.right
            anchors.verticalCenter: parent.verticalCenter
            spacing: Style.space(2)

            Text {
              textFormat: Text.PlainText
              text: strings.t("title")
              color: root.bar.foreground
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.title
              font.bold: true
            }
            Text {
              textFormat: Text.PlainText
              text: strings.t("subtitle").toUpperCase()
              color: Qt.darker(root.bar.foreground, 1.4)
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1.2
            }
          }
        }

        // ---------- Rows ----------
        Repeater {
          model: root.rows

          Item {
            id: rowItem
            required property var modelData
            required property int index
            readonly property bool isSection: modelData.section !== undefined
            readonly property bool hot: root.cursorActive && root.cursor === index

            visible: root.rowShown(modelData)
            width: column.width
            implicitHeight: !visible ? 0 : isSection ? sectionCol.implicitHeight : Math.round(rowLabel.implicitHeight * 1.9)

            Column {
              id: sectionCol
              visible: rowItem.isSection
              width: parent.width
              topPadding: Style.space(8)
              spacing: Style.space(8)
              PanelSeparator { foreground: root.bar.foreground }
              PanelSectionHeader {
                text: rowItem.isSection ? strings.t("section." + rowItem.modelData.section) : ""
                foreground: root.bar.foreground
                fontFamily: root.bar.fontFamily
              }
            }

            Rectangle {
              visible: !rowItem.isSection
              anchors.fill: parent
              anchors.leftMargin: -Style.space(6)
              anchors.rightMargin: -Style.space(6)
              radius: Style.cornerRadius > 0 ? Style.space(4) : 0
              color: Qt.rgba(root.bar.foreground.r, root.bar.foreground.g, root.bar.foreground.b, rowItem.hot ? 0.10 : 0)
            }

            Text {
              id: rowLabel
              visible: !rowItem.isSection
              textFormat: Text.PlainText
              text: rowItem.isSection ? "" : strings.t(rowItem.modelData.key)
              color: root.bar.foreground
              opacity: rowItem.hot ? 1 : 0.75
              font.family: root.bar.fontFamily
              font.pixelSize: Style.font.bodySmall
              elide: Text.ElideRight
              anchors.left: parent.left
              anchors.right: valueArea.left
              anchors.rightMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
            }

            Item {
              id: valueArea
              visible: !rowItem.isSection
              anchors.right: parent.right
              anchors.verticalCenter: parent.verticalCenter
              implicitWidth: rowItem.modelData.type === "toggle" ? toggle.implicitWidth : choiceText.implicitWidth
              implicitHeight: Math.max(toggle.implicitHeight, choiceText.implicitHeight)
              width: implicitWidth
              height: implicitHeight

              ToggleSwitch {
                id: toggle
                visible: rowItem.modelData.type === "toggle"
                checked: root.isOn(rowItem.modelData.key)
                busy: setProc.running && root.pendingKey === rowItem.modelData.key
                interactive: false
                cursorRing: false
                trackHeight: Math.round(rowLabel.font.pixelSize * 1.2)
                foreground: root.bar.foreground
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
              }

              Text {
                id: choiceText
                visible: rowItem.modelData.type !== "toggle"
                textFormat: Text.PlainText
                text: {
                  var row = rowItem.modelData
                  if (row.type === "action") return "\u{F0142}"
                  if (row.type !== "choice") return ""
                  var v = root.values[row.key]
                  var label = v ? strings.t("value." + v) : "—"
                  return rowItem.hot ? "‹  " + label + "  ›" : label
                }
                color: root.bar.foreground
                font.family: root.bar.fontFamily
                font.pixelSize: Style.font.bodySmall
                font.bold: rowItem.modelData.type === "choice"
                anchors.right: parent.right
                anchors.verticalCenter: parent.verticalCenter
              }
            }

            MouseArea {
              visible: !rowItem.isSection
              anchors.fill: parent
              hoverEnabled: true
              cursorShape: Qt.PointingHandCursor
              acceptedButtons: Qt.LeftButton | Qt.RightButton
              onContainsMouseChanged: if (containsMouse) { root.cursorActive = true; root.cursor = rowItem.index }
              onClicked: function(mouse) { root.activate(rowItem.modelData, mouse.button === Qt.RightButton ? -1 : 1) }
            }
          }
        }

        // ---------- Footer ----------
        Text {
          visible: root.errorText !== ""
          width: parent.width
          textFormat: Text.PlainText
          text: root.errorText
          color: Commons.Color.urgent
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          wrapMode: Text.Wrap
        }

        Text {
          width: parent.width
          topPadding: Style.space(6)
          textFormat: Text.PlainText
          text: strings.t("hint")
          color: root.bar.foreground
          opacity: 0.45
          font.family: root.bar.fontFamily
          font.pixelSize: Style.font.caption
          horizontalAlignment: Text.AlignHCenter
          elide: Text.ElideRight
        }
      }
    }
  }
}
