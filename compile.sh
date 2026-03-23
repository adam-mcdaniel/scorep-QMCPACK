#!/bin/bash

QMCPACK_ROOT=$(pwd)

# Module setup based on official QMCPACK Frontier build script
# (config/build_olcf_frontier_ROCm.sh)
# Individually unload conflicting modules instead of "module reset"
for module_name in PrgEnv-gnu PrgEnv-cray PrgEnv-amd PrgEnv-gnu-amd PrgEnv-cray-amd \
                   amd amd-mixed gcc gcc-mixed gcc-native cce cce-mixed rocm
do
  if module is-loaded $module_name ; then module unload $module_name; fi
done

module load PrgEnv-amd amd/6.4.2
module unload darshan-runtime
unset HIP_PATH # prevents interference with clang as HIP compiler

# CRITICAL: unload cray-libsci to avoid libsci_amd_mp.so / libomptarget.so
# constructor clash that causes segfault during dynamic linker init
module unload cray-libsci

module load cray-fftw cray-hdf5-parallel
module load Core/25.03 cmake openblas/0.3.28 boost

# Score-P configuration
export SCOREP_ROOT=$QMCPACK_ROOT/../../
export SCOREP_INSTALL=$SCOREP_ROOT/install
source $SCOREP_ROOT/setup-env.sh

# Score-P wraps Cray compiler wrappers (CC/cc support both HIP and OpenMP offload)
export SCOREP_WRAPPER_COMPILER_CXX=CC
export SCOREP_WRAPPER_COMPILER_CC=cc
export SCOREP_WRAPPER_COMPILER_FC=ftn
export SCOREP_WRAPPER_COMPILER_FLAGS="-D__HIP_PLATFORM_AMD__ -D__HIP_ROCclr__ -Wno-error"

export MPICH_GPU_SUPPORT_ENABLED=1
export CRAY_MPICH_PREFIX=$(dirname $(dirname $(which mpicc)))

module list

rm -Rf build && mkdir build && cd build

cmake -DCMAKE_BUILD_TYPE=Release \
    -DCMAKE_C_COMPILER=${SCOREP_INSTALL}/bin/scorep-cc \
    -DCMAKE_CXX_COMPILER=${SCOREP_INSTALL}/bin/scorep-CC \
    -DCMAKE_CXX_FLAGS="-add-runpath" \
    -DQMC_GPU="hip;openmp" \
    -DQMC_GPU_ARCHS=gfx90a \
    -DQMC_DATA=$QMCPACK_ROOT/QMC_DATA_FULL \
    -DCMAKE_EXE_LINKER_FLAGS="-lmpi_gtl_hsa -L$CRAY_MPICH_PREFIX/lib" \
    -DENABLE_PPCONVERT=OFF \
    ..

make -j64