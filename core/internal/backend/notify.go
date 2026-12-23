package backend

import (
	"context"
	"time"

	"github.com/godbus/dbus/v5"
)

const (
	notifyBusName   = "org.freedesktop.Notifications"
	notifyObjPath   = dbus.ObjectPath("/org/freedesktop/Notifications")
	notifyIface     = "org.freedesktop.Notifications"
	notifyAppName   = "dux-annotate"
	notifyDesktopID = "org.duxlabs.annotate"
)

// sendDesktopNotification emits a best-effort org.freedesktop.Notifications toast over the session bus
// with the app's icon/desktop-entry and an optional image preview path.
// Calling D-Bus directly avoids DMS notify.send overwriting appName/desktop-entry or dropping image-path.
func sendDesktopNotification(ctx context.Context, summary, body, imagePath string) {
	conn, err := dbus.SessionBus()
	if err != nil {
		return
	}
	nctx, cancel := context.WithTimeout(ctx, 2*time.Second)
	defer cancel()
	hints := map[string]dbus.Variant{
		"desktop-entry": dbus.MakeVariant(notifyDesktopID),
	}
	if imagePath != "" {
		hints["image-path"] = dbus.MakeVariant(imagePath)
	}
	obj := conn.Object(notifyBusName, notifyObjPath)
	_ = obj.CallWithContext(
		nctx,
		notifyIface+".Notify",
		0,
		notifyAppName,
		uint32(0),
		notifyDesktopID,
		summary,
		body,
		[]string{},
		hints,
		int32(3000),
	).Err
}
