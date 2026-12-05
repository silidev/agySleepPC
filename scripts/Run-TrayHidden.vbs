Option Explicit

Dim fso, scriptDir, targetScript, shell, cmd
Set fso = CreateObject("Scripting.FileSystemObject")
scriptDir = fso.GetParentFolderName(WScript.ScriptFullName)
targetScript = fso.BuildPath(scriptDir, "Start-TrayIcon.ps1")

Set shell = CreateObject("WScript.Shell")
cmd = "powershell.exe -NoProfile -STA -NonInteractive -WindowStyle Hidden -ExecutionPolicy Bypass -File """ & targetScript & """"
shell.Run cmd, 0, False
