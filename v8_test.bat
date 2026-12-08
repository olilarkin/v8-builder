@echo off

setlocal

set "dir=%~dp0"

if not exist "%dir%\v8" (
  echo V8 not found
  exit /b 1
)

rem Not named "lib": LIB is where the linker looks for libraries, and the
rem names of environment variables are not case sensitive.
set "monolith=%dir%\v8\out\release\obj\v8_monolith.lib"

if not exist "%monolith%" (
  echo %monolith% not found
  exit /b 1
)

rem The sample is built with MSVC (cl.exe), not with the clang-cl that built
rem V8, to check that the library can be used from MSVC. V8's functions that
rem take or return standard library types (NewDefaultPlatform returns a
rem std::unique_ptr) only link if V8 was built against the MSVC standard
rem library.
rem
rem /MT: V8 is built with the static release C runtime, and what links it has
rem to use the same one. The define has to match the build, in which pointer
rem compression is on (the default for 64-bit targets) and the sandbox is off
rem (args/Windows.gn): V8 stops at startup if a program defines otherwise.
call cl.exe /nologo /EHsc /std:c++20 /Zc:__cplusplus /MT ^
  /DV8_COMPRESS_POINTERS ^
  /I"%dir%\v8" /I"%dir%\v8\include" ^
  /Fe".\hello-world" "%dir%\v8\samples\hello-world.cc" ^
  /link "%monolith%" ^
  advapi32.lib dbghelp.lib winmm.lib ws2_32.lib
if errorlevel 1 (
  echo Compilation failed
  exit /b 1
)

call .\hello-world.exe
if errorlevel 1 (
  echo hello-world failed
  exit /b 1
)

endlocal
