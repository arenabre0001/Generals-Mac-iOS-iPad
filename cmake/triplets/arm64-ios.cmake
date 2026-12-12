# Overlay triplet: pin the iOS deployment target so vcpkg-built static libs
# (freetype, curl, openal, ...) match the engine's CMAKE_OSX_DEPLOYMENT_TARGET.
set(VCPKG_TARGET_ARCHITECTURE arm64)
set(VCPKG_CRT_LINKAGE dynamic)
set(VCPKG_LIBRARY_LINKAGE static)
set(VCPKG_CMAKE_SYSTEM_NAME iOS)
set(VCPKG_OSX_SYSROOT iphoneos)
set(VCPKG_OSX_DEPLOYMENT_TARGET "16.0")
set(VCPKG_OSX_ARCHITECTURES arm64)
