@echo off
echo Building small and optimized release APKs...
call flutter build apk --release --split-per-abi --obfuscate --split-debug-info=build/symbols
echo.
echo Build finished! APKs are located in: build\app\outputs\flutter-apk\
pause
