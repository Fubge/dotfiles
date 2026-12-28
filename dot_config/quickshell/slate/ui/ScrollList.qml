// Rows as high as their content, up to maxHeight; more scroll. A row that gets the
// keyboard is scrolled into view
import QtQuick

Flickable {
    id: list
    property int maxHeight: 300
    default property alias content: rows.data

    width: parent.width
    height: Math.min(maxHeight, rows.implicitHeight)
    contentHeight: rows.implicitHeight
    clip: true
    boundsBehavior: Flickable.StopAtBounds
    interactive: contentHeight > height
    Column {
        id: rows
        width: parent.width
        spacing: 2
    }
    readonly property Item focused: Window.activeFocusItem
    onFocusedChanged: {
        for (let item = focused; item; item = item.parent)
            if (item === rows) {
                const y = focused.mapToItem(rows, 0, 0).y;
                contentY = Math.max(Math.min(contentY, y), y + focused.height - height);
                return;
            }
    }
}
