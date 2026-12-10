# Pomodoro

A menu bar Pomodoro timer for macOS, with a pixel capybara whose tomato ripens as each session goes on.

Works on macOS 13 (Ventura) or newer, on Apple Silicon and Intel Macs.

## Install

1. Install Apple's free command line tools (only needed once):
   ```
   xcode-select --install
   ```
2. Download and build:
   ```
   git clone https://github.com/caran5/pomodoro.git
   cd pomodoro
   ./build.sh
   open Pomodoro.app
   ```
3. Optional: drag `Pomodoro.app` into your Applications folder.

The capybara appears in the menu bar. Click it to open the timer, or right-click it for the menu.

Building it yourself means macOS opens it without the "can't be checked" warning.
