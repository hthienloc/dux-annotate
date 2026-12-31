package main

import (
	"bufio"
	"bytes"
	"errors"
	"fmt"
	"io"
	"os"
	"path/filepath"

	"github.com/hthienloc/dux-annotate/core/internal/backend"
	"github.com/spf13/cobra"
)

var rootCmd = &cobra.Command{
	Use:   appID + " [file|-]",
	Short: "Material 3 Expressive screenshot annotation app",
	Long: `Without arguments ` + appID + ` shows its window (starting the app if needed).
Pass a file path or '-' (stdin) to open an image in the annotation editor.`,
	Args:          cobra.MaximumNArgs(1),
	SilenceErrors: true,
	SilenceUsage:  true,
	PreRunE:       shellApp.ResolveConfig,
	RunE: func(_ *cobra.Command, args []string) error {
		if len(args) == 0 {
			return shellApp.CallOrLaunch("ui.show", nil)
		}
		return openInput(args[0])
	},
}

var openCmd = &cobra.Command{
	Use:     "open <file|->",
	Short:   "Open an image file or stdin stream in the annotation editor",
	Args:    cobra.ExactArgs(1),
	PreRunE: shellApp.ResolveConfig,
	RunE: func(_ *cobra.Command, args []string) error {
		return openInput(args[0])
	},
}

var pinCmd = &cobra.Command{
	Use:     "pin <file|->",
	Short:   "Pin an image file or stdin stream directly to a floating window",
	Args:    cobra.ExactArgs(1),
	PreRunE: shellApp.ResolveConfig,
	RunE: func(_ *cobra.Command, args []string) error {
		return pinInput(args[0])
	},
}

var versionCmd = &cobra.Command{
	Use:   "version",
	Short: "Show version information",
	Run: func(*cobra.Command, []string) {
		fmt.Printf("%s %s (commit %s, built %s)\n", appID, Version, Commit, BuildTime)
	},
}

func sendImageInput(method, target string, withSource bool) error {
	var path, source string
	var cleanup bool

	if target == "-" {
		tmpPath, err := writeStdinTempFile()
		if err != nil {
			return err
		}
		path, source, cleanup = tmpPath, "stdin", true
	} else {
		absPath, err := filepath.Abs(target)
		if err != nil {
			return fmt.Errorf("resolve path: %w", err)
		}
		info, err := os.Stat(absPath)
		if err != nil || !info.Mode().IsRegular() {
			return fmt.Errorf("image file not found: %s", absPath)
		}
		path, source = absPath, "file"
	}

	params := map[string]any{"path": path}
	if withSource {
		params["source"] = source
	}
	if err := shellApp.CallOrLaunch(method, params); err != nil {
		if cleanup {
			_ = os.Remove(path)
		}
		return err
	}
	return nil
}

func openInput(target string) error {
	return sendImageInput("editor.open", target, true)
}

func pinInput(target string) error {
	return sendImageInput("pin.open", target, false)
}

func stdinTempExt(head []byte) string {
	switch {
	case len(head) >= 3 && head[0] == 'P' && head[1] == '6' && (head[2] == '\n' || head[2] == '\r' || head[2] == ' ' || head[2] == '\t'):
		return ".ppm"
	case len(head) >= 3 && head[0] == 0xFF && head[1] == 0xD8 && head[2] == 0xFF:
		return ".jpg"
	case len(head) >= 12 && bytes.Equal(head[0:4], []byte("RIFF")) && bytes.Equal(head[8:12], []byte("WEBP")):
		return ".webp"
	case len(head) >= 2 && head[0] == 'B' && head[1] == 'M':
		return ".bmp"
	default:
		return ".png"
	}
}

func writeStdinTempFile() (string, error) {
	br := bufio.NewReaderSize(os.Stdin, 256*1024)
	head, err := br.Peek(16)
	if err != nil && !errors.Is(err, io.EOF) && !errors.Is(err, bufio.ErrBufferFull) {
		return "", fmt.Errorf("read stdin: %w", err)
	}
	if len(head) == 0 {
		return "", fmt.Errorf("stdin is empty")
	}

	f, err := os.CreateTemp("", backend.TempPrefixStdin+"*"+stdinTempExt(head))
	if err != nil {
		return "", fmt.Errorf("create temp file: %w", err)
	}
	tmpPath := f.Name()
	if _, err := io.Copy(f, br); err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return "", fmt.Errorf("read stdin: %w", err)
	}
	if err := f.Close(); err != nil {
		_ = os.Remove(tmpPath)
		return "", fmt.Errorf("close temp file: %w", err)
	}
	return tmpPath, nil
}

func init() {
	rootCmd.PersistentFlags().StringVarP(shellApp.CustomConfigVar(), "config", "c", "", "Path to a UI config dir (containing shell.qml) to use instead of the embedded UI (env: "+envPrefix+"_SHELL_DIR)")

	rootCmd.AddCommand(openCmd)
	rootCmd.AddCommand(pinCmd)
	rootCmd.AddCommand(versionCmd)
	rootCmd.AddCommand(ipcCmd)
	rootCmd.AddCommand(shellApp.Commands()...)
}
