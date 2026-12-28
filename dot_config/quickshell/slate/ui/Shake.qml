// Shakes its head: "no". For things that stand at x 0
import QtQuick

SequentialAnimation {
    id: root
    required property Item target
    component Step: NumberAnimation { target: root.target; property: "x"; duration: 80 }
    Step { to: -8; duration: 60 }
    Step { to: 7 }
    Step { to: -5 }
    Step { to: 3 }
    Step { to: 0 }
}
