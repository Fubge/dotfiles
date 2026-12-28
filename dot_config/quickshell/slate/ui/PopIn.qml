// Round buttons pop in when a menu opens: begin(), each with its own delay
import QtQuick

SequentialAnimation {
    id: root
    required property Item target
    property int delay: 0
    readonly property Translate rise: Translate {}

    function begin(): void {
        target.opacity = 0;
        target.transform = [rise];
        restart();
    }
    PauseAnimation { duration: root.delay }
    ParallelAnimation {
        NumberAnimation { target: root.target; property: "opacity"; to: 1; duration: 200 }
        NumberAnimation { target: root.target; property: "scale"; from: 0.6; to: 1; duration: 340; easing.type: Easing.OutBack }
        NumberAnimation { target: root.rise; property: "y"; from: 14; to: 0; duration: 340; easing.type: Easing.OutBack }
    }
}
