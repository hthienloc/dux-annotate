package backend

import (
	"fmt"
	"os"

	"github.com/duxlabs-dev/dux-go/ipc"
)

// dmsCall sends a single request to the running DMS daemon socket if available.
func dmsCall(method string, params map[string]any) error {
	sock, err := ipc.FindRunningSocket("dms")
	if err != nil {
		return err
	}
	client, err := ipc.Dial(sock)
	if err != nil {
		return err
	}
	defer client.Close()
	resp, err := client.Call(ipc.Request{
		ID:     1,
		Method: method,
		Params: params,
	})
	if err != nil {
		return err
	}
	if resp.Error != "" {
		return fmt.Errorf("dms %s: %s", method, resp.Error)
	}
	return nil
}

// dmsCopyImage delegates PNG clipboard ownership to the persistent DMS daemon so
// copied screenshots remain available after dux-annotate exits.
func dmsCopyImage(pngBytes []byte) error {
	tmpPNG, err := writeTempFile("dux-annotate-dms-clip-*.png", pngBytes)
	if err != nil {
		return err
	}
	defer func() { _ = os.Remove(tmpPNG) }()
	return dmsCall("clipboard.copyFileContents", map[string]any{
		"filePath": tmpPNG,
		"mimeType": "image/png",
	})
}

func dmsCopyText(text string) error {
	return dmsCall("clipboard.copy", map[string]any{
		"text": text,
	})
}
