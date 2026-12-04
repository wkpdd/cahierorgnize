@echo off
rem Runs once, at the end of the automatic Windows installation (copied to C:\OEM).
rem To redo the setup by hand later: open C:\OEM in Windows and run this file as administrator.
powershell -NoProfile -ExecutionPolicy Bypass -File "%~dp0setup.ps1"
