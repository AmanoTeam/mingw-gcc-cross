#!/bin/bash

set -eu

if [ -z "${MINGW_W64_BUILD_DIRECTORY:-}" ]; then
	declare -r build_directory='/var/tmp'
else
	declare -r build_directory="${MINGW_W64_BUILD_DIRECTORY}"
fi

if [ -z "${MINGW_W64_BUILD_PARALLEL_LEVEL:-}" ]; then
	declare -r max_jobs='30'
else
	declare -r max_jobs="${MINGW_W64_BUILD_PARALLEL_LEVEL}"
fi

if [ -z "${MINGW_W64_RELEASE:-}" ]; then
	declare -r gcc_major='16'
else
	declare -r gcc_major="${MINGW_W64_RELEASE}"
fi

declare -r toolchain_directory="${build_directory}/mingw-gcc-cross"
declare -r share_directory="${toolchain_directory}/usr/local/share/mingw"

declare -r workdir="${PWD}"

declare -r revision="$(git rev-parse --short HEAD)"

declare -r gmp_tarball="${build_directory}/gmp.tar.xz"
declare -r gmp_directory="${build_directory}/gmp"

declare -r mpfr_tarball="${build_directory}/mpfr.tar.xz"
declare -r mpfr_directory="${build_directory}/mpfr-master"

declare -r mpc_tarball="${build_directory}/mpc.tar.gz"
declare -r mpc_directory="${build_directory}/mpc-master"

declare -r isl_tarball="${build_directory}/isl.tar.xz"
declare -r isl_directory="${build_directory}/isl-master"

declare -r binutils_tarball="${build_directory}/binutils.tar.xz"
declare -r binutils_directory="${build_directory}/binutils"

declare -r gcc_tarball="${build_directory}/gcc.tar.xz"
declare -r gcc_directory="${build_directory}/gcc-releases-gcc-${gcc_major}"

declare -r zlib_tarball="${build_directory}/zlib-ng.tar.gz"
declare -r zlib_directory="${build_directory}/zlib-ng-develop"

declare -r zstd_tarball="${build_directory}/zstd.tar.gz"
declare -r zstd_directory="${build_directory}/zstd-dev"

declare -r coreutils_tarball="${build_directory}/coreutils.tar.xz"
declare -r coreutils_directory="${build_directory}/coreutils-9.12"

declare -r yasm_tarball="${build_directory}/yasm.tar.gz"
declare -r yasm_directory="${build_directory}/yasm-master"

declare -r ninja_tarball="${build_directory}/ninja.tar.gz"
declare -r ninja_directory="${build_directory}/ninja-1.12.1"

declare -r nz_directory="${workdir}/submodules/nz"
declare -r nz_prefix="${build_directory}/nz"

declare ccflags='-w -O2 -ffunction-sections -fdata-sections'
declare linkflags='-Xlinker -s'

declare -ra targets=(
	'aarch64-w64-mingw32-ucrt'
	'x86_64-w64-mingw32-msvcrt'
	'x86_64-w64-mingw32-ucrt'
	'i686-w64-mingw32-msvcrt'
	'i686-w64-mingw32-ucrt'
)

declare -a binutils_targets=()

for triplet in "${targets[@]}"; do
	declare binutils_target="${triplet/-msvcrt/}"
	binutils_target="${binutils_target/-ucrt/}"
	
	if [[ " ${binutils_targets[*]} " != *" ${binutils_target} "* ]]; then
		binutils_targets+=("${binutils_target}")
	fi
done

declare -ra symlink_tools=(
	'addr2line'
	'ar'
	'as'
	'c++filt'
	'cpp'
	'dlltool'
	'dllwrap'
	'elfedit'
	'dwp'
	'gcc-ar'
	'gcc-nm'
	'gcc-ranlib'
	'gcov'
	'gcov-dump'
	'gcov-tool'
	'gprof'
	'gdb'
	'gdb-add-index'
	'gstack'
	'ld'
	'ld.bfd'
	'ld.gold'
	'lto-dump'
	'nm'
	'objcopy'
	'objdump'
	'ranlib'
	'readelf'
	'size'
	'strings'
	'strip'
	'windmc'
	'windres'
)

declare -ra binutils_tools=(
	'ar'
	'as'
	'ld'
	'ld.bfd'
	'ld.gold'
	'dwp'
	'nm'
	'objcopy'
	'objdump'
	'ranlib'
	'readelf'
	'strip'
	'windmc'
	'windres'
	'dlltool'
	'dllwrap'
)

declare -r PKG_CONFIG_PATH="${toolchain_directory}/lib/pkgconfig"
declare -r PKG_CONFIG_LIBDIR="${PKG_CONFIG_PATH}"
declare -r PKG_CONFIG_SYSROOT_DIR="${toolchain_directory}"

declare -r pkg_cv_ZSTD_CFLAGS="-I${toolchain_directory}/include"
declare -r pkg_cv_ZSTD_LIBS="-L${toolchain_directory}/lib -lzstd"
declare -r ZSTD_CFLAGS="-I${toolchain_directory}/include"
declare -r ZSTD_LIBS="-L${toolchain_directory}/lib -lzstd"

export \
	PKG_CONFIG_PATH \
	PKG_CONFIG_LIBDIR \
	PKG_CONFIG_SYSROOT_DIR \
	pkg_cv_ZSTD_CFLAGS \
	pkg_cv_ZSTD_LIBS \
	ZSTD_CFLAGS \
	ZSTD_LIBS

export ac_cv_header_stdc='yes'

declare build_type="${1}"

if [ -z "${build_type}" ]; then
	build_type='native'
fi

declare is_native='0'

if [ "${build_type}" = 'native' ]; then
	is_native='1'
fi

declare -r build="$("${workdir}/submodules/obggcc/tools/config.guess")"

set +u

if [ -z "${CROSS_COMPILE_TRIPLET}" ]; then
	declare -r host="${build}"
else
	declare -r host="${CROSS_COMPILE_TRIPLET}"
fi

set -u

declare -r \
	build_type \
	is_native

declare exe=''
declare dll='.so'
declare build_nz='1'

if [[ "${host}" = *'-mingw32' ]]; then
	exe='.exe'
	dll='.dll'
	build_nz='0'
fi

if [[ "${host}" = *'-linux-gnu' || "${host}" = *'-linux-musl' || "${host}" = *'-freebsd' ]]; then
	linkflags+=' -Xlinker -z -Xlinker separate-code -Xlinker --rosegment -Xlinker -z -Xlinker pack-relative-relocs'
fi

if [[ "${host}" = *'-darwin'* ]]; then
	linkflags+=' -Xlinker -dead_strip'
else
	linkflags+=' -Xlinker --gc-sections'
fi

if [[ "${host}" = 'x86_64-'* ]]; then
	ccflags+=' -march=x86-64-v3'
elif [[ "${host}" = 'i'*'86-'* ]]; then
	ccflags+=' -march=i686'
elif [[ "${host}" = 'aarch64-'* && "${host}" != *'-darwin'* ]]; then
	ccflags+=' -march=armv8.2-a'
	linkflags+=' -Xlinker -z -Xlinker max-page-size=0x4000'
fi

declare -r \
	gcc_wrapper="${build_directory}/gcc-wrapper${exe}" \
	clang_wrapper="${build_directory}/clang-wrapper${exe}" \
	binutils_gnu_wrapper="${build_directory}/binutils-gnu-wrapper${exe}"

function replace_symlinks() {
	echo "Removing symlinks from '${1}'"
	
	while read source; do
		if [[ "${source}" = *'ldscripts'* ]]; then
			continue
		fi
		
		destination="$(readlink "${source}")"
		
		echo "Replacing symlink at '${source}' with a linker script"
		
		unlink "${source}"
		echo "INPUT(${destination})" > "${source}"
	done <<< "$(find "${1}/lib" -type 'l')"
}

if ! [ -f "${gmp_tarball}" ]; then
	curl \
		--url 'https://github.com/AmanoTeam/gmplib-snapshots/releases/latest/download/gmp.tar.xz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--show-error \
		--location \
		--silent \
		--output "${gmp_tarball}"
	
	tar \
		--directory="$(dirname "${gmp_directory}")" \
		--extract \
		--file="${gmp_tarball}"
	
	patch --directory="${gmp_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Remove-hardcoded-RPATH-and-versioned-SONAME-from-libgmp.patch"
	
	sed \
		--in-place \
		's/-Xlinker --out-implib -Xlinker $lib/-Xlinker --out-implib -Xlinker $lib.a/g' \
		"${gmp_directory}/configure"
fi

if ! [ -f "${mpfr_tarball}" ]; then
	curl \
		--url 'https://github.com/AmanoTeam/mpfr/archive/master.tar.gz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--show-error \
		--location \
		--silent \
		--output "${mpfr_tarball}"
	
	tar \
		--directory="$(dirname "${mpfr_directory}")" \
		--extract \
		--file="${mpfr_tarball}"
	
	cd "${mpfr_directory}"
	autoreconf --force --install
	
	patch --directory="${mpfr_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Remove-hardcoded-RPATH-and-versioned-SONAME-from-libmpfr.patch"
fi

if ! [ -f "${mpc_tarball}" ]; then
	curl \
		--url 'https://github.com/AmanoTeam/mpc/archive/master.tar.gz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--show-error \
		--location \
		--silent \
		--output "${mpc_tarball}"
	
	tar \
		--directory="$(dirname "${mpc_directory}")" \
		--extract \
		--file="${mpc_tarball}"
	
	cd "${mpc_directory}"
	autoreconf --force --install
	
	patch --directory="${mpc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Remove-hardcoded-RPATH-and-versioned-SONAME-from-libmpc.patch"
fi

if ! [ -f "${isl_tarball}" ]; then
	curl \
		--url 'https://github.com/AmanoTeam/isl/archive/master.tar.gz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--show-error \
		--location \
		--silent \
		--output "${isl_tarball}"
	
	tar \
		--directory="$(dirname "${isl_directory}")" \
		--extract \
		--file="${isl_tarball}"
	
	cd "${isl_directory}"
	autoreconf --force --install
	
	patch --directory="${isl_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Remove-hardcoded-RPATH-and-versioned-SONAME-from-libisl.patch"
	
	for name in "${isl_directory}/isl_test"*; do
		echo 'int main() {}' > "${name}"
	done
	
	sed \
		--in-place \
		--regexp-extended \
		's/(allow_undefined)=.*$/\1=no/' \
		"${isl_directory}/ltmain.sh" \
		"${isl_directory}/interface/ltmain.sh"
fi

if ! [ -f "${binutils_tarball}" ]; then
	curl \
		--url 'https://github.com/AmanoTeam/binutils-snapshots/releases/latest/download/binutils.tar.xz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${binutils_tarball}"
	
	tar \
		--directory="$(dirname "${binutils_directory}")" \
		--extract \
		--file="${binutils_tarball}"
	
	if [[ "${host}" = *'-darwin'* ]]; then
		sed \
			--in-place \
			's/$$ORIGIN/@loader_path/g' \
			"${workdir}/submodules/obggcc/patches/0001-Add-relative-RPATHs-to-binutils-host-tools.patch"
	fi
	
	if [[ "${host}" = *'bsd'* ]] || [[ "${host}" = *'dragonfly' ]] then
		sed \
			--in-place \
			's/-Xlinker -rpath/-Xlinker -z -Xlinker origin -Xlinker -rpath/g' \
			"${workdir}/submodules/obggcc/patches/0001-Add-relative-RPATHs-to-binutils-host-tools.patch"
	fi
	
	patch --directory="${binutils_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Add-relative-RPATHs-to-binutils-host-tools.patch"
fi

if ! [ -f "${zlib_tarball}" ]; then
	curl \
		--url 'https://github.com/zlib-ng/zlib-ng/archive/develop.tar.gz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${zlib_tarball}"
	
	tar \
		--directory="$(dirname "${zlib_directory}")" \
		--extract \
		--file="${zlib_tarball}"
	
	sed \
		--in-place \
		's/(UNIX)/(1)/g; s/(NOT APPLE)/(0)/g' \
		"${zlib_directory}/CMakeLists.txt"
fi

if ! [ -f "${zstd_tarball}" ]; then
	curl \
		--url 'https://github.com/facebook/zstd/archive/refs/heads/dev.tar.gz' \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${zstd_tarball}"
	
	tar \
		--directory="$(dirname "${zstd_directory}")" \
		--extract \
		--file="${zstd_tarball}"
	
	sed \
		--in-place \
		's/LANGUAGES C   # M/LANGUAGES C CXX  # M/g' \
		"${zstd_directory}/build/cmake/CMakeLists.txt"
fi

if ! [ -f "${yasm_tarball}" ]; then
	curl \
		--url 'https://github.com/yasm/yasm/archive/master.tar.gz' \
		--retry '30' \
		--retry-delay '0' \
		--retry-all-errors \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${yasm_tarball}"
	
	tar \
		--directory="$(dirname "${yasm_directory}")" \
		--extract \
		--file="${yasm_tarball}"
	
	cd "${yasm_directory}"
	autoreconf --force --install
fi

if ! [ -f "${ninja_tarball}" ]; then
	curl \
		--url 'https://deb.debian.org/debian/pool/main/n/ninja-build/ninja-build_1.12.1.orig.tar.gz' \
		--retry '30' \
		--retry-delay '0' \
		--retry-all-errors \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${ninja_tarball}"
	
	tar \
		--directory="$(dirname "${ninja_directory}")" \
		--extract \
		--file="${ninja_tarball}"
fi

if ! [ -f "${coreutils_tarball}" ]; then
	curl \
		--url 'https://ftp.gnu.org/gnu/coreutils/coreutils-9.12.tar.xz' \
		--retry '30' \
		--retry-delay '0' \
		--retry-all-errors \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${coreutils_tarball}"
	
	tar \
		--directory="$(dirname "${coreutils_directory}")" \
		--extract \
		--file="${coreutils_tarball}"
fi

if ! [ -f "${gcc_tarball}" ]; then
	curl \
		--url "https://github.com/gcc-mirror/gcc/archive/refs/heads/releases/gcc-${gcc_major}.tar.gz" \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${gcc_tarball}"
	
	tar \
		--directory="$(dirname "${gcc_directory}")" \
		--extract \
		--file="${gcc_tarball}"
	
	if [[ "${host}" = *'-darwin'* ]]; then
		sed \
			--in-place \
			's/$$ORIGIN/@loader_path/g' \
			"${workdir}/submodules/obggcc/patches/gcc-16/0007-Add-relative-RPATHs-to-GCC-host-tools.patch"
	fi
	
	if [[ "${host}" = *'bsd'* ]] || [[ "${host}" = *'dragonfly' ]] then
		sed \
			--in-place \
			's/-Xlinker -rpath/-Xlinker -z -Xlinker origin -Xlinker -rpath/g' \
			"${workdir}/submodules/obggcc/patches/gcc-16/0007-Add-relative-RPATHs-to-GCC-host-tools.patch"
	fi
	
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Turn-Wimplicit-function-declaration-back-into-an-warning.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/gcc-16/0002-Fix-libsanitizer-build-on-older-platforms.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/gcc-16/0003-Change-the-default-language-version-for-C-compilation-from-std-gnu23-to-std-gnu17.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0004-Turn-Wimplicit-int-back-into-an-warning.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0005-Turn-Wint-conversion-back-into-an-warning.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/gcc-16/0006-Turn-Wincompatible-pointer-types-back-into-an-warning.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/gcc-16/0007-Add-relative-RPATHs-to-GCC-host-tools.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0001-Prevent-libstdc-from-trying-to-implement-math-stubs.patch"
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/obggcc/patches/0011-Revert-configure-Always-add-pre-installed-header-directories-to-search-path.patch"
	
	patch --directory="${gcc_directory}" --strip='1' --input="${workdir}/submodules/pino/patches/0001-Disable-SONAME-versioning-for-all-target-libraries.patch"
fi

# Follow Debian's approach to remove hardcoded RPATHs from binaries
# https://wiki.debian.org/RpathIssue
sed \
	--in-place \
	--regexp-extended \
	's/(hardcode_into_libs)=.*$/\1=no/' \
	"${isl_directory}/configure" \
	"${mpc_directory}/configure" \
	"${mpfr_directory}/configure" \
	"${gmp_directory}/configure" \
	"${gcc_directory}/libsanitizer/configure"

# Avoid using absolute hardcoded install_name values on macOS
sed \
	--in-place \
	's|-install_name \\$rpath/\\$soname|-install_name @rpath/\\$soname|g' \
	"${isl_directory}/configure" \
	"${mpc_directory}/configure" \
	"${mpfr_directory}/configure" \
	"${gmp_directory}/configure"

# Make GCC build-side modules use CXXFLAGS_FOR_BUILD instead of the host
# CXXFLAGS, which may contain host-specific -march flags.
if ! grep -q '^[[:space:]]*CXXFLAGS="\$(CXXFLAGS_FOR_BUILD)" \\$' "${gcc_directory}/Makefile.in"; then
	sed -i \
		's|^\([[:space:]]*CFLAGS="\$(CFLAGS_FOR_BUILD)" \\\)$|\1\n\tCXXFLAGS="$(CXXFLAGS_FOR_BUILD)" \\|' \
		"${gcc_directory}/Makefile.in" \
		"${gcc_directory}/Makefile.tpl"
fi

# Force GCC and binutils to prefix host tools with the target triplet even in native builds
sed \
	--in-place \
	's/test "$host_noncanonical" = "$target_noncanonical"/false/' \
	"${gcc_directory}/configure" \
	"${binutils_directory}/configure"

[ -d "${gmp_directory}/build" ] || mkdir "${gmp_directory}/build"

cd "${gmp_directory}/build"

declare disable_assembly='--disable-assembly'

if [[ "${host}" != 'mips64el-'* ]]; then
	disable_assembly=''
fi

../configure \
	--host="${host}" \
	--prefix="${toolchain_directory}" \
	--enable-shared \
	--disable-static \
	${disable_assembly} \
	CFLAGS="${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags}"

make all --jobs
make install

[ -d "${mpfr_directory}/build" ] || mkdir "${mpfr_directory}/build"

cd "${mpfr_directory}/build"

../configure \
	--host="${host}" \
	--prefix="${toolchain_directory}" \
	--with-gmp="${toolchain_directory}" \
	--enable-shared \
	--disable-static \
	CFLAGS="${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags}"

make all --jobs
make install

[ -d "${mpc_directory}/build" ] || mkdir "${mpc_directory}/build"

cd "${mpc_directory}/build"

../configure \
	--host="${host}" \
	--prefix="${toolchain_directory}" \
	--with-gmp="${toolchain_directory}" \
	--enable-shared \
	--disable-static \
	CFLAGS="${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags}"

make all --jobs
make install

[ -d "${isl_directory}/build" ] || mkdir "${isl_directory}/build"

cd "${isl_directory}/build"
rm --force --recursive ./*

declare isl_ldflags=''

if [[ "${host}" != *'-darwin'* ]]; then
	isl_ldflags+=" -Xlinker -rpath-link -Xlinker ${toolchain_directory}/lib"
fi

../configure \
	--host="${host}" \
	--prefix="${toolchain_directory}" \
	--with-gmp-prefix="${toolchain_directory}" \
	--enable-shared \
	--disable-static \
	--with-pic \
	CFLAGS="${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags} ${isl_ldflags}"

make all --jobs
make install

[ -d "${zlib_directory}/build" ] || mkdir "${zlib_directory}/build"

cd "${zlib_directory}/build"
rm --force --recursive ./*

cmake \
	-S "${zlib_directory}" \
	-B "${PWD}" \
	-DCMAKE_INSTALL_PREFIX="${toolchain_directory}" \
	-DCMAKE_PLATFORM_NO_VERSIONED_SONAME='ON' \
	-DZLIB_COMPAT='ON' \
	-DBUILD_SHARED_LIBS='ON' \
	-DBUILD_TESTING='OFF'

cmake --build "${PWD}" -- --jobs
cmake --install "${PWD}" --strip

[ -d "${yasm_directory}/build" ] || mkdir "${yasm_directory}/build"

cd "${yasm_directory}/build"

../configure \
	--host="${host}" \
	--prefix="${toolchain_directory}" \
	--enable-shared \
	--disable-static \
	CFLAGS="${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags}"

make all --jobs='1'
make install

[ -d "${coreutils_directory}/build" ] || mkdir "${coreutils_directory}/build"

cd "${coreutils_directory}/build"

CC= CXX= AR= RANLIB= ../configure --prefix="${build_directory}"

make all --jobs
make install

[ -d "${zstd_directory}/.build" ] || mkdir "${zstd_directory}/.build"

cd "${zstd_directory}/.build"
rm --force --recursive ./*

cmake \
	-S "${zstd_directory}/build/cmake" \
	-B "${PWD}" \
	-DCMAKE_C_FLAGS="-DZDICT_QSORT=ZDICT_QSORT_MIN ${ccflags}" \
	-DCMAKE_INSTALL_PREFIX="${toolchain_directory}" \
	-DBUILD_SHARED_LIBS=ON \
	-DZSTD_BUILD_PROGRAMS=OFF \
	-DZSTD_BUILD_TESTS=OFF \
	-DZSTD_BUILD_STATIC=OFF \
	-DCMAKE_PLATFORM_NO_VERSIONED_SONAME=ON

cmake --build "${PWD}"
cmake --install "${PWD}" --strip

if (( build_nz )); then
	[ -d "${nz_directory}/build" ] || mkdir "${nz_directory}/build"
	
	cd "${nz_directory}/build"
	rm --force --recursive ./*
	
	cmake \
		-S "${nz_directory}" \
		-B "${PWD}" \
		-DNOUZEN_LTO='ON' \
		-DCMAKE_C_FLAGS="${ccflags}" \
		-DCMAKE_CXX_FLAGS="${ccflags}" \
		-DCMAKE_INSTALL_PREFIX="${nz_prefix}"
	
	cmake --build "${PWD}" -- --jobs='1'
	cmake --install "${PWD}" --strip
fi

[ -d "${ninja_directory}/build" ] || mkdir "${ninja_directory}/build"

cd "${ninja_directory}/build"
rm --force --recursive ./*

if [[ "${host}" != *'-android'* ]]; then
	cmake \
		-S "${ninja_directory}" \
		-B "${PWD}" \
		-DBUILD_TESTING='OFF' \
		-DCMAKE_POLICY_VERSION_MINIMUM='3.5' \
		-DCMAKE_INSTALL_PREFIX="${toolchain_directory}" \
		-DCMAKE_INSTALL_RPATH='$ORIGIN/../lib'
	
	cmake --build "${PWD}"
	cmake --install "${PWD}" --strip
fi

printf '%s\n' '#!/bin/bash' "${build_directory}/bin/ln --symbolic --relative \"\${@}\"" > "${build_directory}/ln"

chmod +x "${build_directory}/ln"

export PATH="${build_directory}:${PATH}"

if [[ "${host}" = 'arm'*'-android'* ]] || [[ "${host}" = 'i686-'*'-android'* ]] || [[ "${host}" = 'mipsel-'*'-android'* ]]; then
	export \
		ac_cv_func_fseeko='no' \
		ac_cv_func_ftello='no'
fi

if [[ "${host}" = 'armv5'*'-android'* ]]; then
	export PINO_ARM_MODE='true'
fi

if [[ "${host}" = *'-haiku' ]]; then
	export ac_cv_c_bigendian='no'
fi

declare cc='gcc'
declare readelf='readelf'
declare strip='strip'

if ! (( is_native )); then
	cc="${CC}"
	readelf="${READELF}"
	strip="${STRIP}"
fi

sed \
	--in-place \
	--regexp-extended \
	"s/(GCC_MAJOR_VERSION\[\] = )\"[0-9]+\"/\1\"${gcc_major}\"/g" \
	"${workdir}/submodules/obggcc/tools/gcc-wrapper/gcc.c" \

make \
	-C "${workdir}/submodules/obggcc/tools/gcc-wrapper" \
	PREFIX="$(dirname "${gcc_wrapper}")" \
	FLAVOR='MINGW' \
	CFLAGS="-D WCLANG ${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags}"  \
	gcc

cp "${gcc_wrapper}" "${clang_wrapper}"

make \
	-C "${workdir}/submodules/obggcc/tools/gcc-wrapper" \
	PREFIX="$(dirname "${gcc_wrapper}")" \
	FLAVOR='MINGW' \
	CFLAGS="${ccflags}" \
	CXXFLAGS="${ccflags}" \
	LDFLAGS="${linkflags}"  \
	all

[ -d "${binutils_directory}/build" ] || mkdir "${binutils_directory}/build"

cd "${binutils_directory}/build"
rm --force --recursive ./*

../configure \
	--host="${host}" \
	--target="${binutils_targets[0]}" \
	--enable-targets="$(IFS=,; echo "${binutils_targets[*]}")" \
	--program-prefix= \
	--prefix="${toolchain_directory}" \
	--enable-gold \
	--enable-ld \
	--enable-lto \
	--enable-leak-check \
	--enable-compressed-debug-sections='all' \
	--enable-default-compressed-debug-sections-algorithm='zstd' \
	--enable-64-bit-bfd \
	--without-static-standard-libraries \
	--with-sysroot="${toolchain_directory}/${targets[0]}" \
	--with-zstd="${toolchain_directory}" \
	--with-system-zlib \
	--disable-werror \
	CFLAGS="-I${toolchain_directory}/include ${ccflags}" \
	CXXFLAGS="-I${toolchain_directory}/include ${ccflags}" \
	LDFLAGS="-L${toolchain_directory}/lib ${linkflags}"

make all --jobs="${max_jobs}"
make install

for triplet in "${targets[@]}"; do
	declare target="${triplet/-msvcrt/}"
	target="${target/-ucrt/}"

	[ -d "${binutils_directory}/build" ] || mkdir "${binutils_directory}/build"

	cd "${binutils_directory}/build"
	rm --force --recursive ./*

	../configure \
		--host="${host}" \
		--target="${target}" \
		--prefix="${toolchain_directory}" \
		--disable-binutils \
		--disable-gold \
		--disable-ld \
		--disable-gprof \
		--disable-gprofng \
		--enable-leak-check \
		--enable-compressed-debug-sections='all' \
		--enable-default-compressed-debug-sections-algorithm='zstd' \
		--without-static-standard-libraries \
		--with-sysroot="${toolchain_directory}/${triplet}" \
		--with-zstd="${toolchain_directory}" \
		--with-system-zlib \
		CFLAGS="-I${toolchain_directory}/include ${ccflags}" \
		CXXFLAGS="-I${toolchain_directory}/include ${ccflags}" \
		LDFLAGS="-L${toolchain_directory}/lib ${linkflags}"

	make all-gas --jobs="${max_jobs}"
	make install-gas
done

for target in "${binutils_targets[@]}"; do
	for name in "${symlink_tools[@]}"; do
		source="${toolchain_directory}/bin/${name}${exe}"
		destination="${toolchain_directory}/bin/${target}-${name}${exe}"
		
		if [ "${name}" = 'as' ] || ! [ -f "${source}" ]; then
			continue
		fi
		
		if [[ "${host}" = *'-mingw32' ]]; then
			rm --force "${destination}"
			cp "${source}" "${destination}"
		else
			ln \
				--symbolic \
				--relative \
				--force \
				"${source}" \
				"${destination}"
		fi
	done
done

for triplet in "${targets[@]}"; do
	declare target="${triplet/-msvcrt/}"
	target="${target/-ucrt/}"
	
	for name in "${binutils_tools[@]}"; do
		source="${toolchain_directory}/bin/${target}-${name}${exe}"
		destination="${toolchain_directory}/bin/${triplet}-${name}${exe}"
		
		if ! [ -f "${source}" ]; then
			continue
		fi
		
		if [[ "${host}" = *'-mingw32' ]]; then
			rm --force "${destination}"
			cp "${source}" "${destination}"
		else
			ln \
				--symbolic \
				--relative \
				--force \
				"${source}" \
				"${destination}"
		fi
	done
done

unset OBGGCC_LTO
unset MINGW_LTO

for triplet in "${targets[@]}"; do
	declare extra_configure_flags=''
	
	declare specs='%{!Qy: -Qn}'
	
	declare target="${triplet/-msvcrt/}"
	target="${target/-ucrt/}"
	
	declare threads='posix'
	
	if [[ "${target}" = 'aarch64-w64-mingw32' ]]; then
		threads='win32'
	fi
	
	if ! (( is_native )); then
		extra_configure_flags+=" --with-cross-host=${host}"
		extra_configure_flags+=" --with-toolexeclibdir=${toolchain_directory}/${triplet}/lib/"
	fi
	
	if [[ "${host}" != *'-darwin'* ]] && [[ "${host}" != *'-mingw32' ]]; then
		extra_configure_flags+=' --enable-host-bind-now'
	fi
	
	if [[ "${host}" != *'-mingw32' ]]; then
		extra_configure_flags+=' --enable-host-pie'
		extra_configure_flags+=' --enable-host-shared'
	fi
	
	cd "$(mktemp --directory)"
	
	declare sysroot_url="https://github.com/AmanoTeam/MinGW-w64/releases/download/sysroot/${triplet}.tar.xz"
	declare sysroot_file="${PWD}/${triplet}.tar.xz"
	declare sysroot_directory="${PWD}/${triplet}"
	
	curl \
		--url "${sysroot_url}" \
		--retry '30' \
		--retry-all-errors \
		--retry-delay '0' \
		--retry-max-time '0' \
		--location \
		--silent \
		--output "${sysroot_file}"
	
	tar \
		--directory="${toolchain_directory}" \
		--extract \
		--file="${sysroot_file}"
	
	rm --force --recursive ./*
	
	[ -d "${gcc_directory}/build" ] || mkdir "${gcc_directory}/build"
	
	cd "${gcc_directory}/build"
	
	rm --force --recursive ./*
	
	mkdir --parents "${toolchain_directory}/${triplet}/bin"
	
	for name in "${binutils_tools[@]}"; do
		source="${toolchain_directory}/bin/${target}-${name}${exe}"
		destination="${toolchain_directory}/${triplet}/bin/${name}${exe}"
		
		if ! [ -f "${source}" ]; then
			continue
		fi
		
		cp "${binutils_gnu_wrapper}" "${destination}"
	done
	
	rm --force --recursive "${toolchain_directory}/${target}"
	
	ln \
		--symbolic \
		"${toolchain_directory}/${triplet}" \
		"${toolchain_directory}/${target}"
	
	../configure \
		--host="${host}" \
		--target="${target}" \
		--prefix="${toolchain_directory}" \
		--with-gmp="${toolchain_directory}" \
		--with-mpc="${toolchain_directory}" \
		--with-mpfr="${toolchain_directory}" \
		--with-isl="${toolchain_directory}" \
		--with-zstd="${toolchain_directory}" \
		--with-system-zlib \
		--with-gcc-major-version-only \
		--with-sysroot="${toolchain_directory}/${triplet}" \
		--with-native-system-header-dir='/include' \
		--with-default-libstdcxx-abi='new' \
		--includedir="${toolchain_directory}/${triplet}/include" \
		--enable-__cxa_atexit \
		--enable-cet='auto' \
		--enable-checking='release' \
		--enable-clocale='generic' \
		--enable-languages='c,c++' \
		--enable-libstdcxx-backtrace \
		--enable-libstdcxx-filesystem-ts \
		--enable-libstdcxx-static-eh-pool \
		--with-libstdcxx-zoneinfo='static' \
		--with-libstdcxx-lock-policy='atomic' \
		--enable-link-serialization='1' \
		--enable-linker-build-id \
		--enable-lto \
		--enable-plugin \
		--enable-shared \
		--enable-threads="${threads}" \
		--enable-libstdcxx-threads \
		--enable-libssp \
		--disable-libgomp \
		--enable-fixincludes \
		--enable-libstdcxx-verbose \
		--enable-tls \
		--with-specs="${specs}" \
		--with-pic \
		--with-gnu-as \
		--with-gnu-ld \
		--disable-canonical-system-headers \
		--disable-symvers \
		--disable-gnu-unique-object \
		--disable-gnu-indirect-function \
		--disable-multilib \
		--disable-win32-utf8-manifest \
		--disable-werror \
		--without-static-standard-libraries \
		${extra_configure_flags} \
		CFLAGS="-fPIC ${ccflags}" \
		CXXFLAGS="-fPIC ${ccflags}" \
		LDFLAGS="-L${toolchain_directory}/lib ${linkflags}"
	
	declare environment=''
	
	if (( is_native )); then
		environment+="LD_LIBRARY_PATH=${toolchain_directory}/lib PATH=${PATH}:${toolchain_directory}/bin"
	fi
	
	if ! (( is_native )); then
		printf "exec '%s' \"\${@}\"\n" "${triplet}-gcc" > "${build_directory}/${target}-gcc"
		chmod +x "${build_directory}/${target}-gcc"
		
		printf "exec '%s' \"\${@}\"\n" "${triplet}-g++" > "${build_directory}/${target}-g++"
		chmod +x "${build_directory}/${target}-g++"
	fi
	
	env ${environment} make \
		all --jobs="${max_jobs}"
	make install
	
	for name in "${symlink_tools[@]}"; do
		source="${toolchain_directory}/bin/${target}-${name}${exe}"
		destination="${toolchain_directory}/bin/${triplet}-${name}${exe}"
		
		if ! [ -f "${source}" ]; then
			continue
		fi
		
		if [[ "${host}" = *'-mingw32' ]]; then
			echo "- Copying '${source}' to '${destination}'"
			rm --force "${destination}"
			cp "${source}" "${destination}"
		else
			echo "- Symlinking '${source}' to '${destination}'"
			ln \
				--symbolic \
				--relative \
				--force \
				"${source}" \
				"${destination}"
		fi
	done
	
	echo >> "${toolchain_directory}/${triplet}/include/c++/${gcc_major}/${target}/bits/c++config.h"
	cat "${workdir}/patches/c++config.h" >> "${toolchain_directory}/${triplet}/include/c++/${gcc_major}/${target}/bits/c++config.h"
	
	declare gcc_include_dir="${toolchain_directory}/lib/gcc/${target}/${gcc_major}/include"
	declare clang_include_dir="${gcc_include_dir}/clang"
	
	if ! [ -d "${clang_include_dir}" ]; then
		mkdir "${clang_include_dir}"
		
		ln \
			--symbolic \
			--relative \
			"${gcc_include_dir}/"*'.h' \
			"${clang_include_dir}"
		
		rm \
			--force \
			"${clang_include_dir}/"*'intrin'*'.h' \
			"${clang_include_dir}/arm"*'.h' \
			"${clang_include_dir}/"*'3dnow'*'.h' \
			"${clang_include_dir}/stdatomic.h"
	fi
	
	rm --force './libiberty.a'
	
	if [[ "${host}" = *'-mingw32' ]]; then
		cp \
			"${toolchain_directory}/libexec/gcc/${target}/${gcc_major}/liblto_plugin${dll}" \
			"${toolchain_directory}/lib/bfd-plugins"
	else
		ln \
			--symbolic \
			--relative \
			--force \
			"${toolchain_directory}/libexec/gcc/${target}/${gcc_major}/liblto_plugin${dll}" \
			"${toolchain_directory}/lib/bfd-plugins"
	fi
	
	if [[ "${host}" = *'-mingw32' ]]; then
		unlink "${toolchain_directory}/bin/${target}-ld${exe}"
		unlink "${toolchain_directory}/bin/${target}-c++${exe}"
		cp "${toolchain_directory}/bin/${target}-ld.bfd${exe}" "${toolchain_directory}/bin/${target}-ld${exe}"
		cp "${toolchain_directory}/bin/${target}-g++${exe}" "${toolchain_directory}/bin/${target}-c++${exe}"
	fi
	
	mv \
		"${toolchain_directory}/lib/gcc/${target}/${gcc_major}/"*'.'{a,o} \
		"${toolchain_directory}/${triplet}/lib" || true
	
	rm --force --recursive "${toolchain_directory}/${target}"
	
	if (( build_nz )) && [ "${triplet}" != 'i686-w64-mingw32-ucrt' ]; then
		mkdir "${toolchain_directory}/${triplet}/lib/nouzen"
		
		cp \
			--recursive "${nz_prefix}/"* \
			"${toolchain_directory}/${triplet}/lib/nouzen"
		
		mkdir \
			--parent \
			"${toolchain_directory}/${triplet}/lib/nouzen/lib"
		
		mkdir \
			--parent \
			"${toolchain_directory}/${triplet}/lib/nouzen/etc/nouzen/sources.list"
		
		cp \
			"${workdir}/tools/repositories/${triplet}/"*'.conf' \
			"${toolchain_directory}/${triplet}/lib/nouzen/etc/nouzen/sources.list"
		
		declare directory=''
		
		if [ "${triplet}" = 'i686-w64-mingw32-msvcrt' ]; then
			directory='mingw32'
		elif [ "${triplet}" = 'x86_64-w64-mingw32-msvcrt' ]; then
			directory='mingw64'
		elif [ "${triplet}" = 'x86_64-w64-mingw32-ucrt' ] || [ "${triplet}" = 'aarch64-w64-mingw32-ucrt' ]; then
			directory='ucrt64'
		fi
		
		echo "symlink-prefix = ${directory}" > "${toolchain_directory}/${triplet}/lib/nouzen/etc/nouzen/options.conf"
		
		ln \
			--symbolic \
			--relative \
			--force \
			"${toolchain_directory}/${triplet}/lib/nouzen/bin/"* \
			"${toolchain_directory}/${triplet}/bin"
		
		ln \
			--symbolic \
			--relative \
			"${toolchain_directory}/${triplet}/bin/nz" \
			"${toolchain_directory}/bin/${triplet}-nz"
		
		ln \
			--symbolic \
			--relative \
			"${toolchain_directory}/${triplet}/bin/apt" \
			"${toolchain_directory}/bin/${triplet}-apt"
		
		ln \
			--symbolic \
			--relative \
			"${toolchain_directory}/${triplet}/bin/apt-get" \
			"${toolchain_directory}/bin/${triplet}-apt-get"
	fi
	
	if [[ "${host}" = *'-mingw32' ]]; then
		replace_symlinks "${toolchain_directory}/${triplet}" || true
	fi
done

# Delete libtool files and other unnecessary files GCC installs
rm \
	--force \
	--recursive \
	"${toolchain_directory}/share" \
	"${toolchain_directory}/lib/lib"*'.a' \
	"${toolchain_directory}/include" \
	"${toolchain_directory}/lib/pkgconfig" \
	"${toolchain_directory}/lib/cmake"

find \
	"${toolchain_directory}" \
	-name '*.la' -delete -o \
	-name '*.py' -delete -o \
	-name '*.json' -delete

declare cc='gcc'
declare readelf='readelf'

if ! (( is_native )); then
	cc="${CC}"
	readelf="${READELF}"
fi

# Bundle both libstdc++ and libgcc within host tools
if ! (( is_native )) && [[ "${host}" != *'-darwin'* ]]; then
	[ -d "${toolchain_directory}/lib" ] || mkdir "${toolchain_directory}/lib"
	
	declare soname=''
	
	# libestdc++
	declare name=$(realpath $("${cc}" --print-file-name="libestdc++${dll}"))
	
	# libstdc++
	if ! [ -f "${name}" ]; then
		declare name=$(realpath $("${cc}" --print-file-name="libstdc++${dll}"))
	fi
	
	if [[ "${host}" != *'-mingw32' ]]; then
		soname=$("${readelf}" -d "${name}" | grep 'SONAME' | sed --regexp-extended 's/.+\[(.+)\]/\1/g')
	fi
	
	cp "${name}" "${toolchain_directory}/lib/${soname}"
	
	if [[ "${host}" = *'-mingw32' ]]; then
		cp "${name}" "${toolchain_directory}/bin/${soname}"
	fi
	
	# libegcc
	declare name=$(realpath $("${cc}" --print-file-name="libegcc${dll}"))
	
	if ! [ -f "${name}" ]; then
		# libgcc_s
		declare name=$(realpath $("${cc}" --print-file-name="libgcc_s${dll}.1"))
	fi
	
	if ! [ -f "${name}" ]; then
		declare name=$(realpath $("${cc}" --print-file-name="libgcc_s${dll}"))
	fi
	
	if [[ "${host}" = *'-mingw32' ]]; then
		if ! [ -f "${name}" ]; then
			declare name=$(realpath $("${cc}" --print-file-name="libgcc_s_seh${dll}"))
		fi
		
		if ! [ -f "${name}" ]; then
			declare name=$(realpath $("${cc}" --print-file-name="libgcc_s_sjlj${dll}"))
		fi
	fi
	
	if [[ "${host}" != *'-mingw32' ]]; then
		soname=$("${readelf}" -d "${name}" | grep 'SONAME' | sed --regexp-extended 's/.+\[(.+)\]/\1/g')
	fi
	
	cp "${name}" "${toolchain_directory}/lib/${soname}"
	
	if [[ "${host}" = *'-mingw32' ]]; then
		cp "${name}" "${toolchain_directory}/bin/${soname}"
	fi
	
	# libatomic
	declare name=$(realpath $("${cc}" --print-file-name="libatomic${dll}"))
	
	if [[ "${host}" != *'-mingw32' ]]; then
		soname=$("${readelf}" -d "${name}" | grep 'SONAME' | sed --regexp-extended 's/.+\[(.+)\]/\1/g')
	fi
	
	cp "${name}" "${toolchain_directory}/lib/${soname}"
	
	if [[ "${host}" = *'-mingw32' ]]; then
		cp "${name}" "${toolchain_directory}/bin/${soname}"
	fi
	
	declare name=$(realpath $("${cc}" --print-file-name="libiconv${dll}"))
	
	if [ -f "${name}" ]; then
		if [[ "${host}" != *'-mingw32' ]]; then
			soname=$("${readelf}" -d "${name}" | grep 'SONAME' | sed --regexp-extended 's/.+\[(.+)\]/\1/g')
		fi
		
		cp "${name}" "${toolchain_directory}/lib/${soname}"
		
		if [[ "${host}" = *'-mingw32' ]]; then
			cp "${name}" "${toolchain_directory}/bin/${soname}"
		fi
	fi
	
	declare name=$(realpath $("${cc}" --print-file-name="libcharset${dll}"))
	
	if [ -f "${name}" ]; then
		if [[ "${host}" != *'-mingw32' ]]; then
			soname=$("${readelf}" -d "${name}" | grep 'SONAME' | sed --regexp-extended 's/.+\[(.+)\]/\1/g')
		fi
		
		cp "${name}" "${toolchain_directory}/lib/${soname}"
		
		if [[ "${host}" = *'-mingw32' ]]; then
			cp "${name}" "${toolchain_directory}/bin/${soname}"
		fi
	fi
	
	if [[ "${host}" = *'-mingw32' ]]; then
		declare name=$(realpath $("${cc}" --print-file-name="libwinpthread${dll}"))
		cp "${name}" "${toolchain_directory}/bin/${soname}"
	fi
	
	if [[ "${host}" = *'-mingw32' ]]; then
		for triplet in "${targets[@]}"; do
			declare target="${triplet/-msvcrt/}"
			target="${target/-ucrt/}"
			
			for source in "${toolchain_directory}/"{bin,lib}"/lib"*'.dll' "${toolchain_directory}/bin/zlib1.dll"; do
				cp "${source}" "${toolchain_directory}/libexec/gcc/${target}/${gcc_major}"
			done
		done
		
		rm "${toolchain_directory}/lib/lib"*'.'{dll,lib}
	fi
fi

mkdir --parent "${share_directory}"

cp --recursive "${workdir}/tools/dev/"* "${share_directory}"

[ -d "${toolchain_directory}/build" ] || mkdir "${toolchain_directory}/build"

ln \
	--symbolic \
	--relative \
	"${share_directory}/"* \
	"${toolchain_directory}/build"

mkdir "${toolchain_directory}/include"

for triplet in "${targets[@]}"; do
	cp \
		--recursive \
		"${toolchain_directory}/${triplet}/include" \
		"${toolchain_directory}"
	
	rm \
		--force \
		--recursive \
		"${toolchain_directory}/${triplet}/include"
	
	ln \
		--symbolic \
		--relative \
		"${toolchain_directory}/include" \
		"${toolchain_directory}/${triplet}"
	
	cp "${gcc_wrapper}" "${toolchain_directory}/bin/${triplet}-gcc${exe}"
	cp "${gcc_wrapper}" "${toolchain_directory}/bin/${triplet}-g++${exe}"
	cp "${clang_wrapper}" "${toolchain_directory}/bin/${triplet}-clang${exe}"
	cp "${clang_wrapper}" "${toolchain_directory}/bin/${triplet}-clang++${exe}"
done

for directory in "${toolchain_directory}/include/c++/${gcc_major}/"*'-w64-'*; do
	patch --directory="${directory}" --strip='1' --input="${workdir}/patches/0001-Unify-bits-c-config.h-for-MSVCRT-and-UCRT.patch" || true
done

ln \
	--symbolic \
	--relative \
	--force \
	"${toolchain_directory}/x86_64-w64-mingw32-msvcrt" \
	"${toolchain_directory}/x86_64-w64-mingw32"

ln \
	--symbolic \
	--relative \
	--force \
	"${toolchain_directory}/i686-w64-mingw32-msvcrt" \
	"${toolchain_directory}/i686-w64-mingw32"

ln \
	--symbolic \
	--relative \
	--force \
	"${toolchain_directory}/aarch64-w64-mingw32-ucrt" \
	"${toolchain_directory}/aarch64-w64-mingw32"

cp "${build_directory}/soversion-remove" "${toolchain_directory}/bin" || true

if [[ "${host}" = *'-mingw32' ]]; then
	while read name; do
		if [ -f "${name}" ]; then
			chmod 644 "${name}"
		elif [ -d "${name}" ]; then
			chmod 755 "${name}"
		fi
	done <<< "$(find "${toolchain_directory}")"
fi
