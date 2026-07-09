' Launch RemoteTV in system tray — no console window.
' Right-click tray icon → Exit to stop.
Set WshShell = CreateObject("WScript.Shell")
Set FSO = CreateObject("Scripting.FileSystemObject")
dir = FSO.GetParentFolderName(WScript.ScriptFullName)
pyw = dir & "\.venv\Scripts\pythonw.exe"
If Not FSO.FileExists(pyw) Then
  MsgBox "Missing .venv\Scripts\pythonw.exe" & vbCrLf & "Run setup.ps1 first.", 16, "RemoteTV"
  WScript.Quit 1
End If
WshShell.CurrentDirectory = dir
tray = dir & "\tray_app.py"
WshShell.Run """" & pyw & """ """ & tray & """", 0, False
