# Pomodoro

A menu bar Pomodoro timer for macOS with pixel-art characters that show how far along each session is.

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

Your character appears in the menu bar. Click it to open the timer, or right-click it for the menu.

## Characters

Pick from a capybara, MEP frog, tomato, scientist, panda, cheetah, sea otter and penguin. Press `c` in the timer window to go to the next one, or right-click the menu bar icon and choose **Character**. Each one fills in or ripens as the session runs.

Building it yourself means macOS opens it without the "can't be checked" warning.
