import QtQuick
import QtQuick.Shapes
import qs.Commons as Commons

// Faithful 1:1 monochrome Barad hardware silhouette derived from brand-icon.svg:
// unified rounded square with a solid 44% upper ceramic cap, crisp hairline seam,
// matte anodized lower chassis, and signature bottom-right status LED.
// Uses MSAA Shape paths so 12-16px bar icons stay razor-sharp on any wallpaper.
Item {
  id: root

  property real iconSize: Commons.Style.font.icon
  property real artworkScale: 0.96
  property color color: Commons.Color.foreground
  property bool showBadge: false
  property color badgeColor: "#ff5d38"

  width: iconSize
  height: iconSize
  implicitWidth: iconSize
  implicitHeight: iconSize

  Shape {
    id: mark
    anchors.fill: parent
    antialiasing: true
    layer.enabled: true
    layer.samples: 4
    scale: root.artworkScale

    readonly property real s: Math.min(width, height)
    readonly property real ox: (width - s) / 2
    readonly property real oy: (height - s) / 2
    readonly property real r: s * 0.24
    readonly property real splitTop: oy + s * 0.43
    readonly property real splitBot: oy + s * 0.51

    // Upper ceramic slab: rounded top corners, crisp straight seam edge.
    ShapePath {
      fillColor: root.color
      strokeWidth: 0
      startX: mark.ox + mark.r
      startY: mark.oy
      PathLine { x: mark.ox + mark.s - mark.r; y: mark.oy }
      PathArc { x: mark.ox + mark.s; y: mark.oy + mark.r; radiusX: mark.r; radiusY: mark.r }
      PathLine { x: mark.ox + mark.s; y: mark.splitTop }
      PathLine { x: mark.ox; y: mark.splitTop }
      PathLine { x: mark.ox; y: mark.oy + mark.r }
      PathArc { x: mark.ox + mark.r; y: mark.oy; radiusX: mark.r; radiusY: mark.r }
    }

    // Lower anodized housing: matte translucent block with rounded bottom corners.
    ShapePath {
      fillColor: Qt.alpha(root.color, 0.36)
      strokeWidth: 0
      startX: mark.ox
      startY: mark.splitBot
      PathLine { x: mark.ox + mark.s; y: mark.splitBot }
      PathLine { x: mark.ox + mark.s; y: mark.oy + mark.s - mark.r }
      PathArc { x: mark.ox + mark.s - mark.r; y: mark.oy + mark.s; radiusX: mark.r; radiusY: mark.r }
      PathLine { x: mark.ox + mark.r; y: mark.oy + mark.s }
      PathArc { x: mark.ox; y: mark.oy + mark.s - mark.r; radiusX: mark.r; radiusY: mark.r }
      PathLine { x: mark.ox; y: mark.splitBot }
    }

    // Signature bottom-right hardware LED.
    ShapePath {
      id: ledPath
      fillColor: root.showBadge ? root.badgeColor : root.color
      strokeWidth: 0
      readonly property real cx: mark.ox + mark.s * 0.77
      readonly property real cy: mark.oy + mark.s * 0.77
      readonly property real dr: mark.s * (root.showBadge ? 0.125 : 0.10)
      startX: ledPath.cx - ledPath.dr
      startY: ledPath.cy
      PathArc { x: ledPath.cx + ledPath.dr; y: ledPath.cy; radiusX: ledPath.dr; radiusY: ledPath.dr }
      PathArc { x: ledPath.cx - ledPath.dr; y: ledPath.cy; radiusX: ledPath.dr; radiusY: ledPath.dr }
    }
  }
}
