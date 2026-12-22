#!/bin/bash

#windows build (for github "windows-latest")
#this is for 64bit mingw and msys2 install. all is done on the command line.

#will get dependancies, build and install jaero
#NB will create folders at the same level as the JAERO folder. e.g if you cloned into ~/git/JAERO then you will have the following folders..
#~/git/JFFT
#~/git/JAERO
#~/git/libacars
#~/git/libcorrect
#~/git/libaeroambe

#fail on first error
set -e

#update system else we might have a version problem with the upcomeing install
# packages are installed by the workflow (msys2/setup-msys2, UCRT64)
echo "MSYSTEM=$MSYSTEM MINGW_PREFIX=$MINGW_PREFIX"
QMAKE=$(command -v qmake-qt5 || command -v qmake)
MAKE=$(command -v mingw32-make || command -v make)
WINDEPLOYQT=$(command -v windeployqt-qt5 || command -v windeployqt)
echo "using $QMAKE / $MAKE / $WINDEPLOYQT"


#get script path
SCRIPT=$(realpath $0)
SCRIPTPATH=$(dirname $SCRIPT)
cd $SCRIPTPATH/..

#qmqtt
FOLDER="qmqtt"
URL="https://github.com/emqx/qmqtt.git"
if [ ! -d "$FOLDER" ] ; then
    git clone $URL $FOLDER
    cd "$FOLDER"
else
    cd "$FOLDER"
    git pull $URL
fi
"$QMAKE"
"$MAKE"
"$MAKE" install
cd ..

#libacars
FOLDER="libacars"
URL="https://github.com/szpajder/libacars"
if [ ! -d "$FOLDER" ] ; then
    git clone $URL $FOLDER
    cd "$FOLDER"
else
    cd "$FOLDER"
    git pull $URL
fi
rm -fr build
mkdir build && cd build
sed -i -e 's/.*find_library(LIBM m REQUIRED).*/# find_library(LIBM m REQUIRED)/' ../libacars/CMakeLists.txt
cmake -G "MinGW Makefiles" -DCMAKE_INSTALL_PREFIX:PATH=$MINGW_PREFIX/ ..
"$MAKE"
"$MAKE" DESTDIR=/../ install
cd ../..

#qcustomplot
wget -c https://www.qcustomplot.com/release/2.0.1/QCustomPlot.tar.gz -O - | tar -xz
cd qcustomplot
wget -c https://www.qcustomplot.com/release/2.0.1/QCustomPlot-sharedlib.tar.gz -O - | tar -xz
cd qcustomplot-sharedlib/sharedlib-compilation/
"$QMAKE"
"$MAKE"
cp release/qcustomplot2.dll $MINGW_PREFIX/bin/
cp release/libqcustomplot2.dll.a $MINGW_PREFIX/lib/
cp debug/qcustomplotd2.dll $MINGW_PREFIX/bin/
cp debug/libqcustomplotd2.dll.a $MINGW_PREFIX/lib/
cp ../../qcustomplot.h $MINGW_PREFIX/include/
cd ../../..

#libcorrect
FOLDER="libcorrect"
URL="https://github.com/quiet/libcorrect"
if [ ! -d "$FOLDER" ] ; then
    git clone $URL $FOLDER
    cd "$FOLDER"
else
    cd "$FOLDER"
    git pull $URL
fi
rm -fr build
mkdir build && cd build
cmake -G "MinGW Makefiles" -DCMAKE_INSTALL_PREFIX:PATH=$MINGW_PREFIX/ ..
"$MAKE"
"$MAKE" DESTDIR=/../ install
cd ../..

#JFFT
FOLDER="JFFT"
URL="https://github.com/jontio/JFFT"
if [ ! -d "$FOLDER" ] ; then
    git clone $URL $FOLDER
else
    cd "$FOLDER"
    git pull $URL
	cd ..
fi

#libaeroambe
FOLDER="libaeroambe"
URL="https://github.com/jontio/libaeroambe"
if [ ! -d "$FOLDER" ] ; then
    git clone $URL $FOLDER
    cd "$FOLDER"
else
    cd "$FOLDER"
    git pull $URL
fi
cd mbelib-master
rm -fr build
mkdir build && cd build
cmake -G "MinGW Makefiles" -DCMAKE_INSTALL_PREFIX:PATH=$MINGW_PREFIX/ ..
"$MAKE"
"$MAKE" DESTDIR=/../ install
cp libmbe.dll $MINGW_PREFIX/bin/
cd ../../libaeroambe
"$QMAKE"
"$MAKE"
cp release/*.dll $MINGW_PREFIX/bin/
cp release/*.dll.a $MINGW_PREFIX/lib/
cd ../..

#basestation
$SCRIPTPATH/ci-create-basestation.sh

#JAERO
cd $SCRIPTPATH
#needed for github actions
git fetch --prune --unshallow --tags || true
git status > /dev/null 2>&1
PACKAGE_VERSION=$(git describe --tags --match 'v*' --dirty 2> /dev/null | tr -d v)
PACKAGE_NAME=jaero
MAINTAINER=https://github.com/jontio
PACKAGE_SOURCE=https://github.com/jontio/JAERO
echo "PACKAGE_NAME="$PACKAGE_NAME
echo "PACKAGE_VERSION="$PACKAGE_VERSION
echo "MAINTAINER="$MAINTAINER
echo "PACKAGE_SOURCE="$PACKAGE_SOURCE
cd JAERO
"$QMAKE"
"$MAKE"
echo "jaero make done"
mkdir release/jaero
cp release/JAERO.exe release/jaero/
cd release/jaero
echo "starting windeployqt"
# ANGLE / software OpenGL are not shipped in UCRT64; skip them so windeployqt does not fail
"$WINDEPLOYQT" --no-translations --no-angle --no-opengl-sw --force JAERO.exe || echo "windeployqt returned an error, checking result"
if [ ! -f platforms/qwindows.dll ]; then echo "Qt platform plugin missing"; exit 1; fi
# runtime-loaded voice codec plugin (not visible to ldd)
cp $MINGW_PREFIX/bin/aeroambe.dll $PWD || true
cp $MINGW_PREFIX/bin/libmbe.dll $PWD || true
# libcorrect installs its DLL into lib/, not bin/, so ldd cannot find it on PATH
cp $MINGW_PREFIX/lib/libcorrect.dll $PWD
# copy every DLL from the MSYS2 environment that the exe, plugins and Qt plugins need
for i in 1 2 3; do
  for f in JAERO.exe *.dll */*.dll; do
    if [ -f "$f" ]; then
      for d in $(ldd "$f" | awk -v p="$MINGW_PREFIX/" 'index($3,p)==1 {print $3}'); do
        b=$(basename "$d"); if [ ! -f "$b" ]; then cp "$d" . ; fi
      done
    fi
  done
done
ls *.dll
# fail the build if anything the exe or its DLLs need is still unresolved
if ldd JAERO.exe *.dll | grep -iE "not found|=> \?\?\?"; then echo "unresolved DLLs"; exit 1; fi
echo "copying dlls done"
#basestation if available
if [ -f "../../../../basestation/basestation.sqb" ]; then
   echo "basestation.sqb found. including it in package"
   cp ../../../../basestation/basestation.sqb $PWD
else
   echo "basestation.sqb not found. will be missing from package"
fi
#add readme
cat <<EOT > readme.md
# JAERO ${PACKAGE_VERSION}

### OS Name: $(systeminfo | sed -n -e 's/^OS Name://p' | awk '{$1=$1;print}')
### OS Version: $(systeminfo | sed -n -e 's/^OS Version://p' | awk '{$1=$1;print}')
### System Type: $(systeminfo | sed -n -e 's/^System Type://p' | awk '{$1=$1;print}')
### Build Date: $(date -u)

Cheers,<br>
ci-windows-build.sh
EOT
#compress
cd ..
zip -r ${PACKAGE_NAME}_${PACKAGE_VERSION%_*}-1_win_$(uname -m).zip jaero
