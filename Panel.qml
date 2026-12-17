import QtQuick
import QtQuick.Layouts
import Quickshell
import Quickshell.Io
import Quickshell.Services.Mpris
import qs.Commons
import qs.Ui

Panel {
  id: root
  moduleName: "io.github.jeffcortez23.omarchy-vibez"
  ipcTarget: "io.github.jeffcortez23.omarchy-vibez"
  manageIpc: false

  readonly property bool showTitle: setting("showTitle", true) !== false
  readonly property bool showArtist: setting("showArtist", true) !== false
  readonly property bool showLabelOnBar: setting("showLabelOnBar", false) === true
  readonly property int maxLabelWidth: Math.max(Style.space(60), Style.space(Number(setting("maxLabelWidth", 180))))
  readonly property bool hideWhenClosed: setting("hideWhenClosed", false) === true
  readonly property bool notifyOnTrackChange: setting("notifyOnTrackChange", true) !== false
  readonly property bool animatedIcon: setting("animatedIcon", true) !== false
  readonly property string leftClick: String(setting("leftClick", "Open panel"))
  readonly property string scrollAction: String(setting("scrollAction", "Previous/next track"))
  readonly property bool panelOnLeft: leftClick !== "Play/pause"

  readonly property var players: Mpris.players ? Mpris.players.values : []
  readonly property var player: findVibez()
  readonly property bool live: player !== null && player !== undefined
  readonly property bool playing: live && (
    player.playbackState === MprisPlaybackState.Playing ||
    player.isPlaying === true
  )

  readonly property bool isShuffle: !!(player && player.shuffle)
  readonly property int loopState: player ? (player.loopState || 0) : 0

  readonly property string trackTitle: live ? stripTags(player.trackTitle) : ""
  readonly property string trackArtist: live ? stripTags(player.trackArtist) : ""
  readonly property string trackAlbum: live ? stripTags(player.trackAlbum) : ""
  readonly property string artUrl: live ? sanitizeArtUrl(player.trackArtUrl || player.artUrl) : ""
  readonly property string label: barLabel()
  readonly property real trackLength: live ? Math.max(0, Number(player.length || 0)) : 0
  readonly property real trackPosition: live ? Math.max(0, Number(player.position || 0)) : 0

  property string lastNotifiedTrack: ""
  property bool initialTrackSet: false
  property string pendingOsdDirection: "media-next"
  property bool showLyrics: false
  property string lyricsState: "idle" // "idle", "loading", "ready", "empty", "error"
  property string lyricsError: ""
  property bool lyricsSynced: false
  property bool lyricsInstrumental: false
  property var parsedLyrics: []
  property string plainLyricsText: ""
  property int currentLyricIndex: -1
  property string lastLyricsTrackKey: ""

  readonly property string launcherScript: {
    var url = String(Qt.resolvedUrl("scripts/launch-vibez.sh"))
    return url.indexOf("file://") === 0 ? url.substring(7) : url
  }

  readonly property string lyricsScript: {
    var url = String(Qt.resolvedUrl("scripts/get-lyrics.py"))
    return url.indexOf("file://") === 0 ? url.substring(7) : url
  }

  readonly property color contentForeground: bar ? bar.barForeground : Color.foreground
  readonly property color dimForeground: Qt.darker(contentForeground, 1.55)
  readonly property color subtleFill: Style.normalFillFor(contentForeground, Color.accent)
  readonly property color subtleBorder: Style.normalBorderFor(contentForeground, Color.accent)
  readonly property string contentFontFamily: bar ? bar.fontFamily : Style.font.family
  readonly property bool shown: live || !hideWhenClosed

  visible: shown
  implicitWidth: shown ? button.implicitWidth : 0
  implicitHeight: shown ? button.implicitHeight : 0

  Timer {
    interval: 1000
    running: root.playing && root.opened
    repeat: true
    onTriggered: {
      if (root.player) root.player.positionChanged()
      if (root.showLyrics && root.lyricsSynced) root.updateActiveLyric()
    }
  }

  onOpenedChanged: {
    if (root.opened && root.player) root.player.positionChanged()
    if (root.opened && root.showLyrics) root.fetchLyrics(false)
  }

  onTrackTitleChanged: onTrackChanged()
  onTrackArtistChanged: onTrackChanged()

  onTrackPositionChanged: {
    if (root.showLyrics && root.lyricsSynced && root.parsedLyrics.length > 0) {
      root.updateActiveLyric()
    }
  }

  onShowLyricsChanged: {
    if (root.showLyrics) {
      root.fetchLyrics(false)
    }
  }

  Process {
    id: launchVibez
    command: [root.launcherScript]
  }

  Process {
    id: notifyProcess
  }

  Process {
    id: fetchLyricsProc
    stdout: SplitParser {
      splitMarker: "\n"
      onRead: function(line) {
        root.handleLyricsResponse(line)
      }
    }
  }

  IpcHandler {
    target: root.ipcTarget
    function open(): void { root.open() }
    function close(): void { root.close() }
    function show(): void { root.open() }
    function hide(): void { root.close() }
    function toggle(): void { root.toggle() }
    function refresh(): string { if (root.player) root.player.positionChanged(); return "ok" }
    function status(): string { return root.live ? (root.playing ? "playing" : "paused") : "stopped" }
    function track(): string { return root.live ? root.label : "" }
    function title(): string { return root.trackTitle }
    function artist(): string { return root.trackArtist }
    function album(): string { return root.trackAlbum }
    function play(): string { if (root.player && root.player.canPlay) root.player.play(); return "ok" }
    function pause(): string { if (root.player && root.player.canPause) root.player.pause(); return "ok" }
    function playpause(): string { if (root.player) root.player.togglePlaying(); return "ok" }
    function next(): string { root.pendingOsdDirection = "media-next"; if (root.player && root.player.canGoNext) root.player.next(); return "ok" }
    function previous(): string { root.pendingOsdDirection = "media-previous"; if (root.player && root.player.canGoPrevious) root.player.previous(); return "ok" }
    function shuffle(): string { if (root.player) root.toggleShuffle(); return root.isShuffle ? "on" : "off" }
    function repeat(): string { if (root.player) root.cycleRepeat(); return root.repeatStatus() }
    function lyrics(): string { root.showLyrics = !root.showLyrics; return root.showLyrics ? "on" : "off" }
    function launch(): string { launchVibez.running = true; return "ok" }
  }

  TextMetrics {
    id: labelMetrics
    font.family: root.contentFontFamily
    font.pixelSize: Style.font.caption
    text: root.label
  }

  Component {
    id: animatedEqualizerComponent
    Item {
      id: eqItem
      width: Style.space(16)
      height: Style.space(14)

      readonly property color barColor: root.playing ? Color.accent : root.dimForeground
      readonly property bool active: root.playing

      Row {
        anchors.centerIn: parent
        spacing: Style.space(2)

        Rectangle {
          width: Math.max(2, Style.space(2))
          height: eqItem.active ? Math.max(3, Style.space(12)) : Math.max(2, Style.space(3))
          radius: 1
          color: eqItem.barColor
          anchors.bottom: parent.bottom

          SequentialAnimation on height {
            running: eqItem.active
            loops: Animation.Infinite
            NumberAnimation { to: Style.space(4); duration: 320; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(13); duration: 400; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(6); duration: 280; easing.type: Easing.InOutQuad }
          }
        }

        Rectangle {
          width: Math.max(2, Style.space(2))
          height: eqItem.active ? Math.max(3, Style.space(8)) : Math.max(2, Style.space(3))
          radius: 1
          color: eqItem.barColor
          anchors.bottom: parent.bottom

          SequentialAnimation on height {
            running: eqItem.active
            loops: Animation.Infinite
            NumberAnimation { to: Style.space(14); duration: 420; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(3); duration: 340; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(11); duration: 450; easing.type: Easing.InOutQuad }
          }
        }

        Rectangle {
          width: Math.max(2, Style.space(2))
          height: eqItem.active ? Math.max(3, Style.space(14)) : Math.max(2, Style.space(3))
          radius: 1
          color: eqItem.barColor
          anchors.bottom: parent.bottom

          SequentialAnimation on height {
            running: eqItem.active
            loops: Animation.Infinite
            NumberAnimation { to: Style.space(5); duration: 380; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(14); duration: 310; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(7); duration: 420; easing.type: Easing.InOutQuad }
          }
        }

        Rectangle {
          width: Math.max(2, Style.space(2))
          height: eqItem.active ? Math.max(3, Style.space(6)) : Math.max(2, Style.space(3))
          radius: 1
          color: eqItem.barColor
          anchors.bottom: parent.bottom

          SequentialAnimation on height {
            running: eqItem.active
            loops: Animation.Infinite
            NumberAnimation { to: Style.space(12); duration: 450; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(4); duration: 350; easing.type: Easing.InOutQuad }
            NumberAnimation { to: Style.space(10); duration: 390; easing.type: Easing.InOutQuad }
          }
        }
      }
    }
  }

  readonly property bool showBarLabel: root.showLabelOnBar && root.live && root.label !== "" && !(bar && bar.vertical)
  readonly property real renderedLabelWidth: showBarLabel ? Math.min(root.maxLabelWidth, Math.ceil(labelMetrics.width)) : 0

  WidgetButton {
    id: button
    anchors.fill: parent
    bar: root.bar
    labelVisible: false
    hasVisualContent: true
    active: root.opened
    useActiveColor: root.playing
    foreground: root.live
      ? (root.playing ? Color.accent : root.contentForeground)
      : root.dimForeground
    fixedWidth: vertical ? -1 : (root.showBarLabel ? Style.bar.iconSlot + root.renderedLabelWidth + Style.space(6) : Style.bar.iconSlot)
    fixedHeight: vertical ? Style.bar.iconSlot : -1
    tooltipText: root.live
      ? (escapeForAutoText(root.label || root.trackTitle || root.trackArtist) || "vibez")
      : "Launch vibez"

    Row {
      anchors.centerIn: parent
      spacing: Style.space(6)
      scale: button.pressScale

      Item {
        width: Style.bar.iconCanvas
        height: Style.bar.iconCanvas
        anchors.verticalCenter: parent.verticalCenter

        Loader {
          anchors.centerIn: parent
          active: root.animatedIcon && root.live && root.playing
          visible: active
          sourceComponent: animatedEqualizerComponent
        }

        OpticalGlyph {
          anchors.fill: parent
          visible: !(root.animatedIcon && root.live && root.playing)
          text: "\uf001"
          fontFamily: root.contentFontFamily
          fontSize: Style.bar.iconFont
          paintedSize: Style.bar.iconSize
          color: root.live
            ? (root.playing ? Color.accent : root.contentForeground)
            : root.dimForeground
        }
      }

      Text {
        visible: root.showBarLabel
        anchors.verticalCenter: parent.verticalCenter
        text: root.label
        textFormat: Text.PlainText
        color: root.playing ? root.contentForeground : root.dimForeground
        font.family: root.contentFontFamily
        font.pixelSize: Style.font.caption
        renderType: Text.NativeRendering
        elide: Text.ElideRight
        width: root.renderedLabelWidth
      }
    }

    onPressed: function(buttonCode) {
      if (!root.live) {
        launchVibez.running = true
        return
      }

      if ((buttonCode === Qt.LeftButton && !root.panelOnLeft) ||
          buttonCode === Qt.MiddleButton ||
          buttonCode === Qt.RightButton) {
        root.player.togglePlaying()
      } else {
        root.toggle()
      }
    }

    onWheelMoved: function(delta) {
      if (root.scrollAction === "Disabled" || !root.live || !root.player) return
      if (delta > 0 && root.player.canGoNext) {
        root.pendingOsdDirection = "media-next"
        root.player.next()
      } else if (delta < 0 && root.player.canGoPrevious) {
        root.pendingOsdDirection = "media-previous"
        root.player.previous()
      }
    }
  }

  KeyboardPanel {
    id: panel
    anchorItem: button
    owner: root
    bar: root.bar
    open: root.opened
    centerOnBar: true
    focusTarget: keyCatcher
    contentWidth: panel.fittedContentWidth(Style.space(root.live ? (root.showLyrics ? 380 : 360) : 236))
    contentHeight: panel.fittedContentHeight(contentColumn.implicitHeight)

    PanelKeyCatcher {
      id: keyCatcher
      anchors.fill: parent

      onMoveRequested: function(dx, dy) {
        if (dx > 0 && root.player && root.player.canGoNext) {
          root.pendingOsdDirection = "media-next"
          root.player.next()
        } else if (dx < 0 && root.player && root.player.canGoPrevious) {
          root.pendingOsdDirection = "media-previous"
          root.player.previous()
        }
      }
      onActivateRequested: if (root.player) root.player.togglePlaying()
      onCloseRequested: root.close()
      onTabRequested: function(direction) { root.switchPanel(direction) }
      onTextKey: function(text) {
        if (text === " " && root.player) root.player.togglePlaying()
        else if (text === "n" && root.player && root.player.canGoNext) {
          root.pendingOsdDirection = "media-next"
          root.player.next()
        } else if (text === "p" && root.player && root.player.canGoPrevious) {
          root.pendingOsdDirection = "media-previous"
          root.player.previous()
        }
        else if (text === "s" && root.player) root.toggleShuffle()
        else if (text === "r" && root.player) root.cycleRepeat()
        else if ((text === "y" || text === "l") && root.live) root.showLyrics = !root.showLyrics
        else if (text === "o") launchVibez.running = true
      }

      Column {
        id: contentColumn
        width: parent.width
        anchors.horizontalCenter: parent.horizontalCenter
        spacing: Style.space(10)

        Row {
          visible: root.live
          width: parent.width
          spacing: Style.space(12)

          Rectangle {
            id: cover
            width: Style.space(92)
            height: width
            radius: Style.cornerRadius
            color: root.subtleFill
            border.width: Math.max(1, Style.space(1))
            border.color: root.subtleBorder
            clip: true

            Text {
              anchors.centerIn: parent
              text: "\uf001"
              color: Color.accent
              opacity: 0.42
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.displayLarge
            }

            Image {
              anchors.fill: parent
              visible: root.artUrl !== "" && status !== Image.Error
              source: root.artUrl
              sourceSize.width: Style.space(220)
              sourceSize.height: Style.space(220)
              fillMode: Image.PreserveAspectCrop
              asynchronous: true
              cache: true
            }
          }

          Column {
            width: parent.width - cover.width - parent.spacing
            anchors.verticalCenter: cover.verticalCenter
            spacing: Style.space(4)

            Text {
              width: parent.width
              text: root.trackTitle || "vibez"
              textFormat: Text.PlainText
              color: root.contentForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.subtitle
              font.bold: true
              wrapMode: Text.Wrap
              elide: Text.ElideRight
              maximumLineCount: 2
            }

            Text {
              width: parent.width
              text: root.trackArtist || "Apple Music"
              textFormat: Text.PlainText
              color: root.contentForeground
              opacity: 0.82
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.body
              elide: Text.ElideRight
              maximumLineCount: 1
            }

            Text {
              visible: root.trackAlbum !== ""
              width: parent.width
              text: root.trackAlbum
              textFormat: Text.PlainText
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
              elide: Text.ElideRight
              maximumLineCount: 1
            }
          }
        }

        Row {
          visible: !root.live
          width: parent.width
          height: Style.space(38)
          spacing: Style.space(10)

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "\uf001"
            color: root.dimForeground
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.icon
          }

          Text {
            anchors.verticalCenter: parent.verticalCenter
            text: "vibez is not running"
            color: root.dimForeground
            font.family: root.contentFontFamily
            font.pixelSize: Style.font.body
          }
        }

        Column {
          visible: root.live
          width: parent.width
          spacing: Style.space(2)

          PanelSlider {
            width: parent.width
            bar: root.bar
            minimum: 0
            maximum: Math.max(1, root.trackLength)
            value: Math.min(root.trackPosition, Math.max(1, root.trackLength))
            step: 5
            trackHeight: Math.max(3, Style.space(3))
            knobSize: Style.space(10)
            onReleased: function(nextPosition) {
              if (root.player && root.trackLength > 0) root.player.position = nextPosition
            }
          }

          RowLayout {
            width: parent.width

            Text {
              text: root.formatTime(root.trackPosition)
              textFormat: Text.PlainText
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
            }

            Item { Layout.fillWidth: true }

            Text {
              text: root.formatTime(root.trackLength)
              textFormat: Text.PlainText
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
            }
          }
        }

        Item {
          width: parent.width
          height: Style.space(34)

          Row {
            anchors.centerIn: parent
            spacing: Style.space(8)

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\uf074"
              tooltipText: root.isShuffle ? "Shuffle: On" : "Shuffle: Off"
              foreground: root.isShuffle ? Color.accent : root.dimForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              size: Style.space(28)
              bordered: false
              enabled: root.player && root.player.shuffleSupported !== false
              onClicked: root.toggleShuffle()
            }

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\uf048"
              tooltipText: "Previous track"
              foreground: root.contentForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.body
              size: Style.space(28)
              bordered: false
              enabled: root.player && root.player.canGoPrevious
              onClicked: {
                root.pendingOsdDirection = "media-previous"
                root.player.previous()
              }
            }

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.playing ? "\uf04c" : "\uf04b"
              tooltipText: root.playing ? "Pause" : "Play"
              foreground: Color.accent
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.iconLarge
              size: Style.space(34)
              bordered: false
              enabled: root.player && (root.player.canTogglePlaying || root.player.canPlay || root.player.canPause || root.player.canControl)
              onClicked: root.player.togglePlaying()
            }

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\uf051"
              tooltipText: "Next track"
              foreground: root.contentForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.body
              size: Style.space(28)
              bordered: false
              enabled: root.player && root.player.canGoNext
              onClicked: {
                root.pendingOsdDirection = "media-next"
                root.player.next()
              }
            }

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: root.loopState === MprisLoopState.Track ? "\U000f0458" : "\uf01e"
              tooltipText: root.loopState === MprisLoopState.Track ? "Repeat: One" : (root.loopState === MprisLoopState.Playlist ? "Repeat: All" : "Repeat: Off")
              foreground: root.loopState !== MprisLoopState.None ? Color.accent : root.dimForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              size: Style.space(28)
              bordered: false
              enabled: root.player && root.player.loopSupported !== false
              onClicked: root.cycleRepeat()
            }

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\uf02d"
              tooltipText: root.showLyrics ? "Hide lyrics" : "Show lyrics"
              foreground: root.showLyrics ? Color.accent : root.dimForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              size: Style.space(28)
              bordered: false
              enabled: root.live
              onClicked: root.showLyrics = !root.showLyrics
            }

            PanelActionButton {
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\uf120"
              tooltipText: "Open vibez"
              foreground: root.contentForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              size: Style.space(28)
              bordered: false
              onClicked: launchVibez.running = true
            }
          }
        }

        // Lyrics Expandable Section
        Rectangle {
          id: lyricsContainer
          visible: root.showLyrics && root.live
          width: parent.width
          height: root.showLyrics ? Style.space(190) : 0
          radius: Style.cornerRadius
          color: root.subtleFill
          border.width: Math.max(1, Style.space(1))
          border.color: root.subtleBorder
          clip: true

          Item {
            id: lyricsHeader
            width: parent.width
            height: Style.space(24)
            anchors.top: parent.top
            anchors.margins: Style.space(4)

            Text {
              anchors.left: parent.left
              anchors.leftMargin: Style.space(8)
              anchors.verticalCenter: parent.verticalCenter
              text: root.lyricsSynced ? "LYRICS (SYNCED)" : (root.lyricsInstrumental ? "INSTRUMENTAL" : "LYRICS")
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
              font.bold: true
              font.letterSpacing: 1
            }

            PanelActionButton {
              anchors.right: parent.right
              anchors.rightMargin: Style.space(4)
              anchors.verticalCenter: parent.verticalCenter
              iconText: "\uf021"
              tooltipText: "Reload lyrics"
              foreground: root.dimForeground
              hoverColor: Color.accent
              fontFamily: root.contentFontFamily
              fontSize: Style.font.caption
              size: Style.space(20)
              bordered: false
              onClicked: root.fetchLyrics(true)
            }
          }

          Item {
            anchors.top: lyricsHeader.bottom
            anchors.bottom: parent.bottom
            anchors.left: parent.left
            anchors.right: parent.right
            anchors.margins: Style.space(6)

            Text {
              visible: root.lyricsState === "loading"
              anchors.centerIn: parent
              text: "Loading lyrics…"
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.body
            }

            Text {
              visible: root.lyricsState === "empty"
              anchors.centerIn: parent
              text: "No lyrics found for this track"
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.body
            }

            Text {
              visible: root.lyricsInstrumental
              anchors.centerIn: parent
              text: "♪  Instrumental  ♪"
              color: Color.accent
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.heading
              font.bold: true
            }

            Text {
              visible: root.lyricsState === "error"
              anchors.centerIn: parent
              text: root.lyricsError || "Error loading lyrics"
              color: root.dimForeground
              font.family: root.contentFontFamily
              font.pixelSize: Style.font.caption
            }

            ListView {
              id: lyricsListView
              visible: root.lyricsState === "ready" && root.lyricsSynced && !root.lyricsInstrumental
              anchors.fill: parent
              clip: true
              spacing: Style.space(8)
              model: root.parsedLyrics

              delegate: Item {
                width: lyricsListView.width
                height: lyricLineText.implicitHeight + Style.space(4)
                readonly property bool isCurrent: index === root.currentLyricIndex

                Text {
                  id: lyricLineText
                  width: parent.width
                  text: modelData.text || "♪"
                  textFormat: Text.PlainText
                  horizontalAlignment: Text.AlignHCenter
                  wrapMode: Text.Wrap
                  font.family: root.contentFontFamily
                  font.pixelSize: isCurrent ? Style.font.title : Style.font.body
                  font.bold: isCurrent
                  color: isCurrent ? Color.accent : (index < root.currentLyricIndex ? root.dimForeground : root.contentForeground)
                  opacity: isCurrent ? 1.0 : 0.65

                  Behavior on opacity { NumberAnimation { duration: 150 } }
                  Behavior on color { ColorAnimation { duration: 150 } }
                }

                MouseArea {
                  anchors.fill: parent
                  cursorShape: Qt.PointingHandCursor
                  onClicked: {
                    if (root.player && modelData.time >= 0) {
                      root.player.position = modelData.time
                    }
                  }
                }
              }
            }

            Flickable {
              visible: root.lyricsState === "ready" && !root.lyricsSynced && !root.lyricsInstrumental && root.plainLyricsText !== ""
              anchors.fill: parent
              contentWidth: width
              contentHeight: plainLyricsContent.implicitHeight
              clip: true

              Text {
                id: plainLyricsContent
                width: parent.width
                text: root.plainLyricsText
                textFormat: Text.PlainText
                horizontalAlignment: Text.AlignHCenter
                wrapMode: Text.Wrap
                font.family: root.contentFontFamily
                font.pixelSize: Style.font.body
                color: root.contentForeground
                lineHeight: 1.4
              }
            }
          }
        }
      }
    }
  }

  function findVibez() {
    for (var i = 0; i < players.length; i++) {
      var candidate = players[i]
      var identity = String(candidate.identity || "").toLowerCase()
      var desktopEntry = String(candidate.desktopEntry || "").toLowerCase()
      var busName = String(candidate.busName || candidate.dbusName || "").toLowerCase()

      if (identity === "vibez" ||
          desktopEntry === "io.github.simonepelosi.vibez" ||
          desktopEntry === "vibez" ||
          busName.indexOf("org.mpris.mediaplayer2.vibez") !== -1 ||
          busName.indexOf(".vibez") !== -1) {
        return candidate
      }
    }
    return null
  }

  function barLabel() {
    if (!live) return ""
    if (!showTitle && !showArtist) return ""
    if (showTitle && showArtist && trackTitle && trackArtist) return trackTitle + " - " + trackArtist
    if (showTitle && trackTitle) return trackTitle
    if (showArtist && trackArtist) return trackArtist
    return trackTitle || trackArtist
  }

  function showOsdMessage(iconName, text): void {
    if (!text || text === "") return
    var payload = JSON.stringify({
      icon: iconName || "media-next",
      message: text,
      duration: "2500"
    })
    var summoned = false
    try {
      if (bar && bar.shell && typeof bar.shell.summon === "function") {
        summoned = (bar.shell.summon("omarchy.osd", payload) === "ok") || true
      }
    } catch (e) {}
    if (!summoned) {
      notifyProcess.execDetached([
        "quickshell", "-p", "/usr/share/omarchy/shell",
        "ipc", "call", "shell", "summon",
        "omarchy.osd", payload
      ])
    }
  }

  function updateOsdTrack(iconName): void {
    if (!live || trackTitle === "") return
    var msg = trackTitle
    if (trackArtist !== "") msg += " - " + trackArtist
    showOsdMessage(iconName || pendingOsdDirection, msg)
  }

  function onTrackChanged(): void {
    if (!live || trackTitle === "") return
    var key = trackTitle + "::" + trackArtist

    if (!initialTrackSet) {
      initialTrackSet = true
      lastNotifiedTrack = key
    } else if (notifyOnTrackChange) {
      if (lastNotifiedTrack !== key) {
        lastNotifiedTrack = key
        updateOsdTrack(pendingOsdDirection)
        pendingOsdDirection = "media-next"
      }
    }

    if (showLyrics) {
      fetchLyrics(false)
    }
  }

  function toggleShuffle(): void {
    if (player) {
      player.shuffle = !player.shuffle
      showOsdMessage("media", player.shuffle ? "Shuffle: On" : "Shuffle: Off")
    }
  }

  function cycleRepeat(): void {
    if (!player) return
    if (player.loopState === MprisLoopState.None) {
      player.loopState = MprisLoopState.Playlist
      showOsdMessage("media", "Repeat: All")
    } else if (player.loopState === MprisLoopState.Playlist) {
      player.loopState = MprisLoopState.Track
      showOsdMessage("media", "Repeat: One")
    } else {
      player.loopState = MprisLoopState.None
      showOsdMessage("media", "Repeat: Off")
    }
  }

  function repeatStatus(): string {
    if (!player) return "none"
    if (player.loopState === MprisLoopState.Track) return "track"
    if (player.loopState === MprisLoopState.Playlist) return "playlist"
    return "none"
  }

  function fetchLyrics(force): void {
    if (!live || trackTitle === "") {
      lyricsState = "empty"
      return
    }
    var key = trackTitle + "::" + trackArtist
    if (!force && lyricsState === "ready" && lastLyricsTrackKey === key) return
    lastLyricsTrackKey = key
    lyricsState = "loading"
    lyricsSynced = false
    lyricsInstrumental = false
    parsedLyrics = []
    plainLyricsText = ""
    currentLyricIndex = -1

    fetchLyricsProc.running = false
    var args = [
      lyricsScript,
      "--artist", trackArtist,
      "--title", trackTitle,
      "--album", trackAlbum,
      "--duration", String(Math.round(trackLength))
    ]
    if (force) args.push("--no-cache")
    fetchLyricsProc.command = args
    Qt.callLater(function() { fetchLyricsProc.running = true })
  }

  function handleLyricsResponse(rawJson): void {
    try {
      var data = JSON.parse(rawJson)
      if (!data.ok) {
        lyricsState = "error"
        lyricsError = data.error || "Failed to load lyrics"
        return
      }
      if (data.notFound) {
        lyricsState = "empty"
        return
      }
      if (data.instrumental) {
        lyricsInstrumental = true
        lyricsState = "ready"
        return
      }
      if (data.synced && String(data.synced).trim() !== "") {
        var lines = parseLRC(data.synced)
        if (lines.length > 0) {
          parsedLyrics = lines
          lyricsSynced = true
          lyricsState = "ready"
          updateActiveLyric()
          return
        }
      }
      if (data.plain && String(data.plain).trim() !== "") {
        plainLyricsText = data.plain
        lyricsSynced = false
        lyricsState = "ready"
        return
      }
      lyricsState = "empty"
    } catch (e) {
      lyricsState = "error"
      lyricsError = "Error parsing lyrics"
    }
  }

  function parseLRC(lrcText) {
    var lines = String(lrcText || "").split("\n")
    var result = []
    var timestampRegex = /\[(\d{1,2}):(\d{2})(?:\.(\d+))?\]/g
    for (var i = 0; i < lines.length; i++) {
      var line = lines[i]
      var times = []
      var match
      var lastIndex = 0
      timestampRegex.lastIndex = 0
      while ((match = timestampRegex.exec(line)) !== null) {
        var mins = parseInt(match[1], 10)
        var secs = parseInt(match[2], 10)
        var msStr = match[3] || "0"
        var ms = parseFloat("0." + msStr)
        times.push(mins * 60 + secs + ms)
        lastIndex = timestampRegex.lastIndex
      }
      var text = line.substring(lastIndex).trim()
      if (text.length > 0 || times.length > 0) {
        for (var t = 0; t < times.length; t++) {
          result.push({ time: times[t], text: text })
        }
      }
    }
    result.sort(function(a, b) { return a.time - b.time })
    return result
  }

  function updateActiveLyric(): void {
    if (!lyricsSynced || parsedLyrics.length === 0) return
    var pos = trackPosition
    var found = -1
    for (var i = 0; i < parsedLyrics.length; i++) {
      if (parsedLyrics[i].time <= pos) {
        found = i
      } else {
        break
      }
    }
    if (found !== currentLyricIndex) {
      currentLyricIndex = found
      if (lyricsListView && found >= 0) {
        lyricsListView.positionViewAtIndex(found, ListView.Center)
      }
    }
  }

  function formatTime(seconds) {
    if (!seconds || seconds <= 0) return "0:00"
    var totalSeconds = Math.floor(seconds)
    var minutes = Math.floor(totalSeconds / 60)
    var remainingSeconds = totalSeconds % 60
    return minutes + ":" + (remainingSeconds < 10 ? "0" : "") + remainingSeconds
  }

  function stripTags(raw) {
    if (raw === null || raw === undefined) return ""
    return String(raw).replace(/<[^>]*>/g, "").trim()
  }

  function escapeForAutoText(raw) {
    if (raw === null || raw === undefined) return ""
    var str = stripTags(raw)
    return str.replace(/&/g, "&amp;")
              .replace(/</g, "&lt;")
              .replace(/>/g, "&gt;")
              .replace(/"/g, "&quot;")
              .replace(/'/g, "&#39;")
  }

  function sanitizeArtUrl(rawUrl) {
    if (rawUrl === null || rawUrl === undefined) return ""
    var url = String(rawUrl).trim()
    if (url === "") return ""

    try {
      if (!url.startsWith("https://")) return ""

      var match = url.match(/^https:\/\/([a-zA-Z0-9.\-_]+)(?::[0-9]+)?(\/[^\s<>"'{}|\\^`]*)?$/)
      if (!match || !match[1]) return ""

      var host = match[1].toLowerCase()
      if (host.indexOf("..") !== -1 || host.startsWith(".") || host.endsWith(".")) return ""

      // Whitelist strictly to Apple Music / iTunes CDN domains with dot-boundary checks
      var allowedApexDomains = ["mzstatic.com", "apple.com", "icloud.com", "mzstatic.akadns.net"]
      for (var i = 0; i < allowedApexDomains.length; i++) {
        var apex = allowedApexDomains[i]
        if (host === apex || host.endsWith("." + apex)) {
          return url
        }
      }

      return ""
    } catch (e) {
      return ""
    }
  }
}
