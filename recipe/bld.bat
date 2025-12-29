@echo ON
setlocal enabledelayedexpansion

:: Ensure conda's Python is used, not CUDA's python.bat
set "PYTHON_EXE=%BUILD_PREFIX%\python.exe"
if not exist "%PYTHON_EXE%" set "PYTHON_EXE=%PREFIX%\python.exe"

mkdir build
cd build


if "%qt_version%"=="5" set WITH_QT="-DWITH_QT=5"
if "%qt_version%"=="6" set WITH_QT="-DWITH_QT=6"
:REM hmaarrfk -- 2025/05
:REM Qt 6.9 seems to be injecting bad flags into the build process
:REM https://github.com/conda-forge/qt-main-feedstock/issues/332
if "%qt_version%"=="6" "%PYTHON_EXE%" -c "import os; p = os.path.join(os.environ['LIBRARY_PREFIX'], 'lib', 'cmake', 'Qt6Test', 'Qt6TestTargets.cmake'); lines = open(p).readlines(); open(p, 'w').writelines(l for l in lines if 'INTERFACE_COMPILE_DEFINITIONS' not in l)"
if "%qt_version%"=="none" set WITH_QT="-DWITH_QT=0"

for /F "tokens=1,2 delims=. " %%a in ("%PY_VER%") do (
   set "PY_MAJOR=%%a"
   set "PY_MINOR=%%b"
)
set PY_LIB=python%PY_MAJOR%%PY_MINOR%.lib

:: Workaround for building LAPACK headers with C++17
:: see https://github.com/conda-forge/opencv-feedstock/pull/363#issuecomment-1604972688
set "CXXFLAGS=%CXXFLAGS% -D_CRT_USE_C_COMPLEX_H"

:: CMake/OpenCV like Unix-style paths for some reason.
set UNIX_PREFIX=%PREFIX:\=/%
set UNIX_LIBRARY_PREFIX=%LIBRARY_PREFIX:\=/%
set UNIX_LIBRARY_BIN=%LIBRARY_BIN:\=/%
set UNIX_LIBRARY_INC=%LIBRARY_INC:\=/%
set UNIX_LIBRARY_LIB=%LIBRARY_LIB:\=/%
set UNIX_SP_DIR=%SP_DIR:\=/%
set UNIX_SRC_DIR=%SRC_DIR:\=/%

:: FFMPEG building requires pkgconfig
set PKG_CONFIG_PATH=%UNIX_LIBRARY_PREFIX%/lib/pkgconfig

for /F "delims=" %%i in ('%PYTHON% -c "import numpy; print(numpy.get_include())"') do set NUMPY_INCLUDE=%%i
set UNIX_NUMPY_INCLUDE=%NUMPY_INCLUDE:\=/%
echo Numpy include dir: %NUMPY_INCLUDE%
echo Unix-style Numpy include dir: %UNIX_NUMPY_INCLUDE%

:: Remove the hard dependencies on glib-2 from harfbuzz
:: https://github.com/conda-forge/harfbuzz-feedstock/pull/146
set "pc=%LIBRARY_PREFIX%\lib\pkgconfig\harfbuzz.pc"
findstr /R /V "^Requires\.private" "%pc%" | findstr /R /V "^Libs\.private" > harfbuzz.pc
move /Y harfbuzz.pc "%pc%"

REM Determine if CUDA is enabled based on cuda_compiler_version
if not "%cuda_compiler_version%"=="" (
    if not "%cuda_compiler_version%"=="None" (
        set "ENABLE_CUDA=1"
        
        REM Copy CUDA Video Codec SDK files if CUDA_PATH is set
        if defined CUDA_PATH (
            echo Copying CUDA Video Codec SDK files from %CUDA_PATH%
            if exist "%CUDA_PATH%\include\cuviddec.h" (
                copy "%CUDA_PATH%\include\cuviddec.h" "%BUILD_PREFIX%\cuviddec.h"
                copy "%CUDA_PATH%\include\nvcuvid.h" "%BUILD_PREFIX%\nvcuvid.h"
                copy "%CUDA_PATH%\include\nvEncodeAPI.h" "%BUILD_PREFIX%\nvEncodeAPI.h"

                copy "%CUDA_PATH%\include\cuviddec.h" "%LIBRARY_INC%\cuviddec.h"
                copy "%CUDA_PATH%\include\nvcuvid.h" "%LIBRARY_INC%\nvcuvid.h"
                copy "%CUDA_PATH%\include\nvEncodeAPI.h" "%LIBRARY_INC%\nvEncodeAPI.h"

                copy "%CUDA_PATH%\include\cuviddec.h" "%LIBRARY_PREFIX%\cuviddec.h"
                copy "%CUDA_PATH%\include\nvcuvid.h" "%LIBRARY_PREFIX%\nvcuvid.h"
                copy "%CUDA_PATH%\include\nvEncodeAPI.h" "%LIBRARY_PREFIX%\nvEncodeAPI.h"
            )
            if exist "%CUDA_PATH%\lib\x64\nvcuvid.lib" (
                copy "%CUDA_PATH%\lib\x64\nvcuvid.lib" "%LIBRARY_LIB%\nvcuvid.lib"
                copy "%CUDA_PATH%\lib\x64\nvencodeapi.lib" "%LIBRARY_LIB%\nvencodeapi.lib"
            )
        )
    )
)

REM Set CUDA-specific options based on whether CUDA is enabled
if "%ENABLE_CUDA%"=="1" (
    set CUDA_OPTIONS=-DCUDA_FAST_MATH=1                                             ^
    -DENABLE_FAST_MATH=1                                                            ^
    -DWITH_CUDA=1                                                                   ^
    -DWITH_CUBLAS=1                                                                 ^
    -DWITH_CUDNN=1                                                                  ^
    -DWITH_NVCUVID=0                                                                ^
    -DWITH_NVCUVENC=0                                                               ^
    -DCUDA_ARCH_BIN="7.5 8.0 8.6 8.9 9.0 12.0"                                      ^
    -DCUDA_ARCH_PTX="12.0"                                                          ^
    -DENABLE_CUDA_FIRST_CLASS_LANGUAGE=ON                                           ^
    -DOPENCV_DNN_CUDA=ON                                                            ^
    -DWITH_OPENGL=1                                                                 ^
    -DWITH_OPENCL=1                                                                 ^
    -DWITH_OPENCLAMDFFT=0                                                           ^
    -DWITH_OPENCLAMDBLAS=0                                                          ^
    -DWITH_OPENCL_D3D11_NV=1                                                        ^
    -DOPENCV_ENABLE_NONFREE=ON
) else (
    set CUDA_OPTIONS=-DWITH_CUDA=0 ^
    -DWITH_OPENCL=0                                                                 ^
    -DWITH_OPENCLAMDFFT=0                                                           ^
    -DWITH_OPENCLAMDBLAS=0                                                          ^
    -DWITH_OPENCL_D3D11_NV=0
)

cmake -LAH -G "Ninja"                                                               ^
    -DCMAKE_CXX_STANDARD=17                                                         ^
    -DCMAKE_BUILD_TYPE="Release"                                                    ^
    -DCMAKE_INSTALL_PREFIX=%UNIX_LIBRARY_PREFIX%                                    ^
    -DCMAKE_PREFIX_PATH=%UNIX_LIBRARY_PREFIX%                                       ^
    -DOPENCV_CONFIG_INSTALL_PATH=cmake                                              ^
    -DOPENCV_BIN_INSTALL_PATH=bin                                                   ^
    -DOPENCV_LIB_INSTALL_PATH=lib                                                   ^
    -DOPENCV_GENERATE_SETUPVARS=OFF                                                 ^
    -DOPENCV_DOWNLOAD_TRIES=1;2;3;4;5                                               ^
    -DOPENCV_DOWNLOAD_PARAMS=INACTIVITY_TIMEOUT;30;TIMEOUT;180;SHOW_PROGRESS        ^
    -DWITH_LAPACK=1                                                                 ^
    -DLAPACK_INCLUDE_DIR=%UNIX_LIBRARY_INC%                                         ^
    -DLAPACK_LAPACKE_H=lapacke.h                                                    ^
    -DLAPACK_CBLAS_H=cblas.h                                                        ^
    -DLAPACK_LIBRARIES=%UNIX_LIBRARY_LIB%/lapack.lib;%UNIX_LIBRARY_LIB%/cblas.lib   ^
    -DWITH_AVIF=1                                                                   ^
    -DWITH_EIGEN=1                                                                  ^
    -DENABLE_CONFIG_VERIFICATION=ON                                                 ^
    -DENABLE_PRECOMPILED_HEADERS=OFF                                                ^
    -DBUILD_TESTS=0                                                                 ^
    -DBUILD_DOCS=0                                                                  ^
    -DBUILD_PERF_TESTS=0                                                            ^
    -DBUILD_ZLIB=0                                                                  ^
    -DBUILD_opencv_bioinspired=0                                                    ^
    -DBUILD_TIFF=0                                                                  ^
    -DBUILD_PNG=0                                                                   ^
    -DWITH_PROTOBUF=1                                                               ^
    -DBUILD_PROTOBUF=0                                                              ^
    -DPROTOBUF_UPDATE_FILES=1                                                       ^
    -DBUILD_OPENEXR=0                                                               ^
    -DWITH_OPENEXR=1                                                                ^
    -DBUILD_JPEGXL=0                                                                ^
    -DWITH_JPEGXL=1                                                                 ^
    -DBUILD_JASPER=0                                                                ^
    -DWITH_JASPER=1                                                                 ^
    -DWITH_OPENJPEG=0                                                               ^
    -DBUILD_JPEG=0                                                                  ^
    -DBUILD_WEBP=0                                                                  ^
    -DWITH_WEBP=1                                                                   ^
    %CUDA_OPTIONS%                                                                  ^
    -DWITH_1394=0                                                                   ^
    -DWITH_OPENNI=0                                                                 ^
    -DWITH_HDF5=1                                                                   ^
    -DOPENCV_ENABLE_PKG_CONFIG=1                                                    ^
    -DWITH_FFMPEG=1                                                                 ^
    -DWITH_FREETYPE=1                                                               ^
    -DWITH_TENGINE=0                                                                ^
    -DWITH_GSTREAMER=0                                                              ^
    -DWITH_TESSERACT=0                                                              ^
    -DWITH_VTK=0                                                                    ^
    -DWITH_WIN32UI=0                                                                ^
    %WITH_QT%                                                                       ^
    -DINSTALL_C_EXAMPLES=0                                                          ^
    -DOPENCV_EXTRA_MODULES_PATH=%UNIX_SRC_DIR%/opencv_contrib/modules               ^
    -DPYTHON_EXECUTABLE=""                                                          ^
    -DPYTHON_INCLUDE_DIR=""                                                         ^
    -DPYTHON_PACKAGES_PATH=""                                                       ^
    -DPYTHON_LIBRARY=""                                                             ^
    -DBUILD_opencv_python2=0                                                        ^
    -DPYTHON2_EXECUTABLE=""                                                         ^
    -DPYTHON2_INCLUDE_DIR=""                                                        ^
    -DPYTHON2_NUMPY_INCLUDE_DIRS=""                                                 ^
    -DPYTHON2_LIBRARY=""                                                            ^
    -DPYTHON2_PACKAGES_PATH=""                                                      ^
    -DOPENCV_PYTHON2_INSTALL_PATH=""                                                ^
    -DBUILD_opencv_python3=0                                                        ^
    -DPYTHON_EXECUTABLE=%UNIX_PREFIX%/python                                        ^
    -DPYTHON_INCLUDE_DIR=%UNIX_PREFIX%/include                                      ^
    -DPYTHON_PACKAGES_PATH=%UNIX_SP_DIR%                                            ^
    -DPYTHON_LIBRARY=%UNIX_PREFIX%/libs/%PY_LIB%                                    ^
    -DPYTHON_NUMPY_INCLUDE_DIRS=%UNIX_NUMPY_INCLUDE%                                ^
    -DBUILD_opencv_python3=1                                                        ^
    -DOPENCV_SKIP_PYTHON_LOADER=0                                                   ^
    -DPYTHON3_EXECUTABLE=%UNIX_PREFIX%/python                                       ^
    -DPYTHON3_INCLUDE_DIR=%UNIX_PREFIX%/include                                     ^
    -DPYTHON3_NUMPY_INCLUDE_DIRS=%UNIX_NUMPY_INCLUDE%                               ^
    -DPYTHON3_LIBRARY=%UNIX_PREFIX%/libs/%PY_LIB%                                   ^
    -DPYTHON3_PACKAGES_PATH=%UNIX_SP_DIR%                                           ^
    -DOPENCV_PYTHON3_INSTALL_PATH=%UNIX_SP_DIR%                                     ^
    -DOPENCV_PYTHON_PIP_METADATA_INSTALL=ON                                         ^
    -DOPENCV_PYTHON_PIP_METADATA_INSTALLER:STRING="conda"                           ^
    ..
if %ERRORLEVEL% neq 0 (type CMakeError.log && exit 1)

cmake --build . --target install --config Release
if %ERRORLEVEL% neq 0 exit 1
