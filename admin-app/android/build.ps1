param(
    [Parameter(Mandatory)][string]$KeyStore,
    [Parameter(Mandatory)][string]$PasswordFile
)
$ErrorActionPreference="Stop"
$PSNativeCommandUseErrorActionPreference=$true
$tools=Join-Path $env:ANDROID_HOME "build-tools/35.0.0"
$jar=Join-Path $env:ANDROID_HOME "platforms/android-36/android.jar"
$build=Join-Path $PSScriptRoot "build"
$stage=Join-Path $build ([Guid]::NewGuid().ToString("N"))
New-Item -Path "$stage/classes","$stage/dex" -ItemType Directory -Force |Out-Null
$final=Join-Path $build "Ginata-Admin-1.0.2.apk"
# Use the host application's launcher artwork, including every device density.
$hostRes=Join-Path $PSScriptRoot "../../frontend/android/app/src/main/res"
Copy-Item -LiteralPath "$PSScriptRoot/res" -Destination "$stage/res" -Recurse
foreach($density in @("mdpi","hdpi","xhdpi","xxhdpi","xxxhdpi")){
    $dir="mipmap-$density"
    New-Item -Path "$stage/res/$dir" -ItemType Directory |Out-Null
    foreach($asset in @("ic_launcher.png","ic_launcher_foreground.png")){
        Copy-Item -LiteralPath "$hostRes/$dir/$asset" -Destination "$stage/res/$dir/"
    }
}
Copy-Item -LiteralPath "$hostRes/mipmap-anydpi-v26" -Destination "$stage/res/mipmap-anydpi-v26" -Recurse
Copy-Item -LiteralPath "$hostRes/values/colors.xml" -Destination "$stage/res/values/colors.xml"
& "$tools/aapt2.exe" compile --dir "$stage/res" -o "$stage/resources.zip"
& "$tools/aapt2.exe" link -o "$stage/package.apk" --manifest "$PSScriptRoot/AndroidManifest.xml" -I $jar "$stage/resources.zip"
& "$env:JAVA_HOME/bin/javac.exe" --release 8 -encoding UTF-8 -classpath $jar -d "$stage/classes" "$PSScriptRoot/src/AdminActivity.java"
& "$env:JAVA_HOME/bin/jar.exe" cf "$stage/compiled.jar" -C "$stage/classes" .
& "$env:JAVA_HOME/bin/java.exe" -cp "$tools/lib/d8.jar" com.android.tools.r8.D8 --release --lib $jar --min-api 26 --output "$stage/dex" "$stage/compiled.jar"
& "$env:JAVA_HOME/bin/jar.exe" uf "$stage/package.apk" -C "$stage/dex" classes.dex
& "$tools/zipalign.exe" -p 4 "$stage/package.apk" "$stage/aligned.apk"
$secure=Get-Content -LiteralPath $PasswordFile | ConvertTo-SecureString
$pointer=[Runtime.InteropServices.Marshal]::SecureStringToBSTR($secure)
try {
    $env:GINATA_ADMIN_SIGN_PASSWORD=[Runtime.InteropServices.Marshal]::PtrToStringBSTR($pointer)
    & "$tools/apksigner.bat" sign --ks $KeyStore --ks-type PKCS12 --ks-pass env:GINATA_ADMIN_SIGN_PASSWORD --key-pass env:GINATA_ADMIN_SIGN_PASSWORD --v4-signing-enabled false --out $final "$stage/aligned.apk"
} finally {
    [Runtime.InteropServices.Marshal]::ZeroFreeBSTR($pointer)
    Remove-Item Env:GINATA_ADMIN_SIGN_PASSWORD -ErrorAction SilentlyContinue
}
& "$tools/apksigner.bat" verify --verbose --print-certs $final
& "$tools/zipalign.exe" -c -p 4 $final
Get-FileHash -Algorithm SHA256 $final
