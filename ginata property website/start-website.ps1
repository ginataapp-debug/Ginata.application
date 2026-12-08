# Serves the Ginata website and web app at http://127.0.0.1:3000.
Set-Location -LiteralPath $PSScriptRoot
Start-Process "http://127.0.0.1:3000/"
Start-Process "http://127.0.0.1:3000/app/"
python -m http.server 3000 --bind 127.0.0.1
