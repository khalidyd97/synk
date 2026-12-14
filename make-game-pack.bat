@echo off
rem Make one SYNK game pack (.zip) from a SuperStar game: drag onto this file the game's folder
rem (for example E:\YG\YG holding "files" and the .xapk), or its "files" folder and its .xapk / .apk.
rem The pack holds the songs with their details, the game's look (song list videos, art, colours) and its icon.
rem Copy it to the phone, then in SYNK: Games > + Add game > pick the pack.
setlocal EnableDelayedExpansion
if "%~1"=="" (
    echo Drag the game's folder, or its files folder and its .xapk / .apk, onto this file.
    pause
    exit /b 1
)
set /p "NAME=Game name (Enter for the folder name, for example SuperStar YG): "
rem First run: install the readers the tool needs (Unity data, images, video, tables).
python -c "import UnityPy, cv2, numpy, PIL, imageio_ffmpeg, Crypto" 2>nul || (
    echo Installing the tool's Python packages ^(first run only^)...
    python -m pip install --user UnityPy opencv-python-headless numpy pillow imageio-ffmpeg pycryptodome
)
if defined NAME (
    python "%~dp0tools\make_game_pack.py" %* --name "!NAME!"
) else (
    python "%~dp0tools\make_game_pack.py" %*
)
pause
