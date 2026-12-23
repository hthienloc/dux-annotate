package main

import (
	"fmt"
	"io"
	"os"
	"path/filepath"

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

func openInput(target string) error {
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
		if err != nil || info.IsDir() {
			return fmt.Errorf("image file not found: %s", absPath)
		}
		path, source = absPath, "file"
	}

	if err := shellApp.CallOrLaunch("editor.open", map[string]any{
		"path":   path,
		"source": source,
	}); err != nil {
		if cleanup {
			_ = os.Remove(path)
		}
		return err
	}
	return nil
}

func pinInput(target string) error {
	var path string
	var cleanup bool

	if target == "-" {
		tmpPath, err := writeStdinTempFile()
		if err != nil {
			return err
		}
		path, cleanup = tmpPath, true
	} else {
		absPath, err := filepath.Abs(target)
		if err != nil {
			return fmt.Errorf("resolve path: %w", err)
		}
		info, err := os.Stat(absPath)
		if err != nil || info.IsDir() {
			return fmt.Errorf("image file not found: %s", absPath)
		}
		path = absPath
	}

	if err := shellApp.CallOrLaunch("pin.open", map[string]any{
		"path": path,
	}); err != nil {
		if cleanup {
			_ = os.Remove(path)
		}
		return err
	}
	return nil
}

func writeStdinTempFile() (string, error) {
	f, err := os.CreateTemp("", appID+"-stdin-*.png")
	if err != nil {
		return "", fmt.Errorf("create temp file: %w", err)
	}
	tmpPath := f.Name()
	n, err := io.Copy(f, os.Stdin)
	if err != nil {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return "", fmt.Errorf("read stdin: %w", err)
	}
	if n == 0 {
		_ = f.Close()
		_ = os.Remove(tmpPath)
		return "", fmt.Errorf("stdin is empty")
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
