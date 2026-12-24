$ErrorActionPreference = 'Stop'
Push-Location $PSScriptRoot
try {
    $env:PATH = 'D:\Qt\Tools\mingw1510_64\bin;D:\Qt\6.12.1\mingw_64\bin;D:\Qt\Tools\Ninja;' + $env:PATH
    & 'D:\Qt\Tools\CMake_64\bin\cmake.exe' --preset qt-debug
    if ($LASTEXITCODE) { throw 'Configure failed' }
    & 'D:\Qt\Tools\CMake_64\bin\cmake.exe' --build --preset qt-debug
    if ($LASTEXITCODE) { throw 'Build failed' }
    & '.\build\appuart_tool.exe' @args
} finally { Pop-Location }
