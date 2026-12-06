// SPDX-FileCopyrightText: 2026 mnnoee
// SPDX-License-Identifier: Apache-2.0

package config

import (
	"fmt"
	"os"
	"path/filepath"
	"regexp"
	"strings"

	"github.com/BurntSushi/toml"
	"github.com/mnnoee/jealous-vault/internal/safepath"
)

// migration moves a configuration file from one schema version to the next.
// from 0 means the file predates schema versioning and has no schema_version
// key yet. New migrations are appended to migrations, never inserted: files
// migrate strictly one version at a time.
type migration struct {
	from  int
	to    int
	name  string
	apply func(data []byte) ([]byte, []string, error)
}

var migrations = []migration{
	{
		from:  0,
		to:    1,
		name:  "stamp schema_version = 1",
		apply: stampSchemaVersion,
	},
}

var schemaVersionKey = regexp.MustCompile(`(?m)^\s*schema_version\s*=\s*(\d+)\s*$`)

// Migrate rewrites the configuration at path to CurrentSchemaVersion,
// applying one migration per schema version and validating the result
// before anything is written. With dryRun the changes are only reported.
// It returns a human readable list of applied changes; an empty list means
// the file is already current.
func Migrate(path string, dryRun bool) ([]string, error) {
	data, err := safepath.ReadFile(path)
	if err != nil {
		return nil, err
	}

	var changes []string
	for {
		version, err := readSchemaVersion(data)
		if err != nil {
			return nil, err
		}
		if version > CurrentSchemaVersion {
			return nil, fmt.Errorf(
				"config schema_version %d is newer than this binary supports (%d): upgrade jealous-vault",
				version, CurrentSchemaVersion)
		}
		if version == CurrentSchemaVersion {
			break
		}
		m, ok := nextMigration(version)
		if !ok {
			return nil, fmt.Errorf(
				"no migration from config schema_version %d to %d: report this as a bug",
				version, CurrentSchemaVersion)
		}
		updated, applied, err := m.apply(data)
		if err != nil {
			return nil, fmt.Errorf("migration %q failed: %w", m.name, err)
		}
		changes = append(changes, applied...)
		data = updated
	}

	if _, err := Parse(path, data); err != nil {
		return nil, fmt.Errorf("migrated config is invalid: %w", err)
	}
	if len(changes) == 0 {
		return changes, nil
	}
	if dryRun {
		return changes, nil
	}
	if err := writeConfig(path, data); err != nil {
		return nil, err
	}
	return changes, nil
}

// nextMigration finds the migration that moves version to the next schema.
func nextMigration(version int) (migration, bool) {
	for _, m := range migrations {
		if m.from == version {
			return m, true
		}
	}
	return migration{}, false
}

// readSchemaVersion returns the schema_version value in the document, or 0
// when the key is absent. It decodes into a map so that unknown or future
// keys do not fail the read.
func readSchemaVersion(data []byte) (int, error) {
	var doc map[string]any
	if _, err := toml.Decode(string(data), &doc); err != nil {
		return 0, fmt.Errorf("parse config: %w", err)
	}
	v, ok := doc["schema_version"]
	if !ok {
		return 0, nil
	}
	n, ok := v.(int64)
	if !ok || n < 0 {
		return 0, fmt.Errorf("schema_version must be a non-negative integer, got %v", v)
	}
	return int(n), nil
}

// stampSchemaVersion sets schema_version on the document, replacing an
// existing key or inserting the line before the first non-comment line so
// that comments and formatting elsewhere stay untouched.
func stampSchemaVersion(data []byte) ([]byte, []string, error) {
	line := fmt.Sprintf("schema_version = %d", CurrentSchemaVersion)
	text := string(data)
	if schemaVersionKey.MatchString(text) {
		updated := schemaVersionKey.ReplaceAllString(text, line)
		return []byte(updated), []string{"set schema_version to " + line}, nil
	}
	return []byte(insertBeforeBody(text, line)),
		[]string{"added " + line}, nil
}

// insertBeforeBody puts line after the leading comment block of a TOML
// document, or at the very top when the document starts with a key.
func insertBeforeBody(text, line string) string {
	lines := strings.Split(text, "\n")
	insert := len(lines)
	for i, l := range lines {
		trimmed := strings.TrimSpace(l)
		if trimmed == "" || strings.HasPrefix(trimmed, "#") {
			continue
		}
		insert = i
		break
	}
	head := append([]string{}, lines[:insert]...)
	if len(head) > 0 && strings.TrimSpace(head[len(head)-1]) != "" &&
		strings.HasPrefix(strings.TrimSpace(head[len(head)-1]), "#") {
		head = append(head, "") // keep a blank line between comments and keys
	}
	head = append(head, line)
	return strings.Join(append(head, lines[insert:]...), "\n")
}

// writeConfig saves data at path atomically, keeping the file mode.
func writeConfig(path string, data []byte) error {
	mode := os.FileMode(0o600)
	if st, err := os.Stat(path); err == nil {
		mode = st.Mode().Perm()
	}
	tmp := path + ".migrate.tmp"
	if err := os.WriteFile(tmp, data, mode); err != nil {
		return err
	}
	if err := os.Rename(tmp, path); err != nil {
		_ = os.Remove(tmp)
		return err
	}
	if dir := filepath.Dir(path); dir != "" {
		_ = os.Chmod(dir, 0o750) // best effort, like init
	}
	return nil
}
