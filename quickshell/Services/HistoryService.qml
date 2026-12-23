pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property var items: []

    function refresh() {
        Backend.call("history.list", null, res => {
            if (res?.error)
                console.warn("history.list failed:", res.error);
            else if (res && res.items)
                root.items = res.items;
        });
    }

    function deleteItem(id) {
        Backend.call("history.delete", {
            "id": id
        }, res => {
            if (res?.error)
                console.warn("history.delete failed:", res.error);
            else if (res && res.items)
                root.items = res.items;
        });
    }

    function clear() {
        Backend.call("history.clear", null, res => {
            if (res?.error)
                console.warn("history.clear failed:", res.error);
            else if (res && res.items)
                root.items = res.items;
        });
    }

    Component.onCompleted: {
        Backend.subscribe("history", data => {
            if (data && data.items)
                root.items = data.items;
        });
    }
}
