## Summary

<!-- Briefly describe what this PR changes and why. -->

## Type of Change

- [ ] Bug fix
- [ ] New feature
- [ ] Ryoku integration / theme improvement
- [ ] Refactor / cleanup
- [ ] Documentation

## Testing Checklist

- [ ] `bash -n backend/launch.sh backend/start.sh bin/ryoku-nvim install.sh uninstall.sh`
- [ ] `python3 -m py_compile backend/nvim_bridge.py tests/test_ide.py`
- [ ] `python3 tests/test_ide.py`
- [ ] Verified QML loads cleanly (offscreen or live Wayland)
- [ ] Checked for hardcoded personal paths or secrets

## Notes / Limitations

<!-- Mention any environment limitations (e.g. could not test live Wayland). -->
