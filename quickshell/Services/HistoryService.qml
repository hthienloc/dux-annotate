pragma Singleton
pragma ComponentBehavior: Bound

import QtQuick
import Quickshell

Singleton {
    id: root

    property var items: []

    function applyListCall(method, params) {
        Backend.call(method, params, res => {
            if (res?.error)
                console.warn(method + " failed:", res.error);
            else if (res && res.items)
                root.items = res.items;
        });
    }

    function refresh() {
        applyListCall("history.list", null);
    }

    function deleteItem(id) {
        applyListCall("history.delete", { "id": id });
    }

    function clear() {
        applyListCall("history.clear", null);
    }

    Component.onCompleted: {
        Backend.subscribe("history", data => {
            if (data && data.items)
                root.items = data.items;
        });
    }
}
