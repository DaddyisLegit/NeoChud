# Ryoku Desktop Status Emitter and File Integration Implementation Plan

> **For agentic workers:** REQUIRED SUB-SKILL: Use superpowers:subagent-driven-development or superpowers:executing-plans to implement this plan task-by-task. Steps use checkbox (`- [ ]`) syntax for tracking.

**Goal:** Emit live IDE status to `~/.cache/ryoku/ide_status.json` and support desktop file associations/dropping via installer configuration.

**Architecture:** The Python Msgpack-RPC bridge (`backend/nvim_bridge.py`) will write state updates asynchronously to `~/.cache/ryoku/ide_status.json`. The installer script (`install.sh`) will register native desktop file associations for code files.

**Tech Stack:** Python 3, JSON, Bash, Quickshell / QML.

**Spec:** Extend Ryoku integration without altering core editor speed or introducing unstable background workers.

## Global Constraints

- Non-blocking filesystem writes (`~/.cache/ryoku/ide_status.json`).
- Zero performance regression on Neovim startup or editing latency.
- Graceful failure handling if Ryoku cache directory is absent.

## Review Focus

1. **Missing Cache Directory:** If `~/.cache/ryoku` does not exist, the bridge must create it or fail silently without crashing.
2. **Rapid State Changes:** Frequent edits should not flood the disk; state writes should be debounced or batched.
3. **Desktop File Drop:** Opening multiple files from the Ryoku desktop file manager should pass them correctly to the Neovim instance.

---

### Task 1: Status Emitter in `backend/nvim_bridge.py`

**Files:**
- Modify: `backend/nvim_bridge.py`
- Test: `tests/test_ide.py`

**Interfaces:**
- Produces: Writes `~/.cache/ryoku/ide_status.json` on state push.

- [ ] **Step 1: Add status emitter logic to `backend/nvim_bridge.py`**
- [ ] **Step 2: Add test in `tests/test_ide.py`**
- [ ] **Step 3: Run verification and commit**
