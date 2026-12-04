@echo off
cd /d E:\labubu\game\maiyatang\ElectronHost\src\hook
set FLEXSDK=%USERPROFILE%\SDKs\flex416
set PLAYERGLOBAL=%USERPROFILE%\SDKs\playerglobal32_0.swc
set JAVA=D:\path\jre8\bin\java.exe
"%JAVA%" -Duser.language=en -Duser.country=US "-Dflexlib=%FLEXSDK%\frameworks" -jar "%FLEXSDK%\lib\mxmlc.jar" ^
    -load-config= "-source-path+=E:\labubu\game\maiyatang\ElectronHost\src\hook" ^
    "-source-path+=E:\labubu\game\maiyatang\ElectronHost\src\util" ^
    "-output=E:\labubu\game\maiyatang\ElectronHost\src\hook\dist\hook.swf" ^
    -swf-version=11 "-external-library-path+=%PLAYERGLOBAL%" ^
    -debug=false -optimize=true -locale=en_US -includes+=mythkF5 -includes+=mythkF9 -includes+=JChainFilter ^
    "E:\labubu\game\maiyatang\ElectronHost\src\hook\Hook.as" > "E:\labubu\game\maiyatang\ElectronHost\src\hook\mxmlc-out.txt" 2>&1
echo exit=%errorlevel%
