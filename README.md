# Irony

Application that gives its users the ability to examine situations and inner workings of the T8 and T7 games in forensic detail.
The application only works with the PC version of both games.

## Features

- View situations from front, top and side or directly inside the game in 3D.
- Record situations from practice mode, live games and replays.
- Automatically record and save live games and replays.
- Examine the recorded situations frame by frame.
- Save and open recordings into/from files, or export them as JSON for use in your own tools.
- Examine hit lines, hurt cylinders, projectiles, player colliders and wall colliders.
- Examine stage walls, broken walls and floor gimmicks.
- Measure startup, active and recovery frames as well as the frame advantage.
- Precisely measure attack range, attack height and attack's recovery range.
- Precisely measure distance and angle to opponent and wall.
- Precisely measure hit lines, hurt cylinders and projectile height.
- Examine posture, blocking and crushing frame by frame.
- Examine realignment (tracking): what it turns towards, how fast, how much is left of it and when it ends.
- See the direction the body is facing and the direction of movement.
- Examine throw escapes: escape window, input mode, correct and attempted inputs.
- Examine health, rage, heat and combo damage frame by frame.
- Record suspicious replays and examine player inputs frame by frame.
- Lab hard-to-execute situations, or make choreographies using tool assisted input in practice mode and replays.
- Save the state of the game and restore it later within the same practice session or replay.
- Pause the game, advance it frame by frame, slow it down or speed it up in practice mode and replays.
- Use the saved states as the initial state that the tool assisted inputs are simulated from.
- Iterate quickly while making tool assisted input choreographies by using fast simulation.
- Look at situations from any angle using the free look camera.
- Measure any distance you are interested in using the measure tool.

## Quick Video Demonstration

[![Irony - Demonstration](https://img.youtube.com/vi/gzJJUjVC3SY/0.jpg)](https://www.youtube.com/watch?v=gzJJUjVC3SY)

## Installation

### Windows

1. Download the latest release from [here](https://github.com/tomislav-ivankovic/Irony/releases/latest).
2. Extract the `.zip` archive anywhere you want.
3. Run `irony_injector.exe` from the extracted archive.
4. Launch the game using Steam.
5. Once in the game, press `Tab` to open the UI.

(You can also run `irony_injector.exe` after the game already started.)

### Linux

1. Download the latest release from [here](https://github.com/tomislav-ivankovic/Irony/releases/latest).
2. Extract the `.zip` archive anywhere you want.
3. Launch the game using Steam.
4. Use proton to run `irony_injector.exe` with `only_inject` command line argument inside the same Wine prefix that the game is running in:
    - For native Steam installation the command looks something like this:

    ```bash
    STEAM_COMPAT_CLIENT_INSTALL_PATH=$HOME/.local/share/Steam \
    STEAM_COMPAT_DATA_PATH=$HOME/.local/share/Steam/steamapps/compatdata/1778820 \
    WINEPREFIX=$HOME/.local/share/Steam/steamapps/compatdata/1778820/pfx \
    $HOME/.local/share/Steam/compatibilitytools.d/GE-Proton10-20/proton run \
    Z:/home/user_name/path_to_irony_folder/irony_injector.exe only_inject
    ```

    - For flatpak Steam installation the command looks something like this:

    ```bash
    flatpak run --command=bash com.valvesoftware.Steam -c '
    STEAM_COMPAT_CLIENT_INSTALL_PATH=$HOME/.var/app/com.valvesoftware.Steam/.steam/root \
    STEAM_COMPAT_DATA_PATH=$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/compatdata/1778820 \
    WINEPREFIX=$HOME/.var/app/com.valvesoftware.Steam/.local/share/Steam/steamapps/compatdata/1778820/pfx \
    $HOME/.var/app/com.valvesoftware.Steam/.steam/root/compatibilitytools.d/GE-Proton10-20/proton run \
    Z:/home/user_name/path_to_irony_folder/irony_injector.exe only_inject
    '
    ```

    - Modify the command to reflect location of `steamapps` directory you installed the game in, version of proton you are running the game with and location of your Irony directory.
    - Alternatively you can use [Steam Tinker Launch](https://github.com/sonic2kk/steamtinkerlaunch) to launch the injector along with the game.

5. Once injected, press `Tab` to open the UI.

(If you use the above commands to run `irony_injector.exe` before starting the game, the launch will stall, making the game never start up.)

## Building From Source

Take a look inside the [build.zig.zon](./build.zig.zon) file.
Under the property `.zig_version` there is a version of the Zig programming language that the project is to be compiled with.
Install that version of the Zig compiler onto your machine using the [official Zig tutorial](https://ziglang.org/learn/getting-started).

To make sure that your version of the Zig compiler matches the `.zig_version`, execute:

```bash
zig version
```

To build the project in debug mode set your current directory to the repository root and execute:

```bash
zig build
```

To build the project in release mode execute:

```bash
zig build --release=fast
```

Either way, after the compilation is over the binaries will be placed inside `zig-out/bin`.

To run the application while developing execute:

```bash
zig build run
```

If you have only one of the games running you can disable the compilation of the other game's DLL using `-Dt7=false` or `-Dt8=false` command line arguments:

```bash
zig build run -Dt7=false
zig build run -Dt8=false
```

To run the project's tests execute:

```bash
zig build test
```

If you are on Linux, use `-fwine` to run tests inside Wine.

```bash
zig build test -fwine
```

To do that, make sure you have Wine installed and make sure that your default Wine prefix has `dxvk` and `vkd3d` installed.
You can use the following command to install these:

```bash
winetricks dxvk vkd3d
```

## Not Open Source

While this application is free to download and its source code is publicly available for inspection, the license that the code is under limits the legal rights of the public in a way that makes this software NOT open source.
A more accurate way to describe this software is "source-available".
For more details look at the [license](./LICENSE.md).

## Support

To support me and this project you can donate using one of the following links:

- [One Time Donation](https://donate.stripe.com/5kQ8wI2qi1zbdWkgUPao800)
- [Recurring Donation](https://donate.stripe.com/fZu4gsd4W0v77xWeMHao801)

Additionally, if you are recruiting software developers, and you like what you see here, you can offer me a job by contacting me via email: [jobs@tomislav-ivankovic.from.hr](mailto:jobs@tomislav-ivankovic.from.hr)
