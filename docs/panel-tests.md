# LCD and touch tests

Run as root on the FK743M5-XIH6 Buildroot console, one test at a time. Both use DRM/KMS, not fbdev.

- `test_lcd` shows animated color ripples until Ctrl-C. Use `-t` / `--time` for duration in seconds and `-b` / `--brightness` for a temporary level from 0 to 100. Example: `test_lcd -t 10 -b 70`.
- `test_touch` draws colored trails as you drag your fingers. Trails remain after you lift your fingers. Press Ctrl-C to exit.
