#!/usr/bin/env bash
#SBATCH -A csc688
#SBATCH -N 128
#SBATCH -p batch
#SBATCH --exclusive
#SBATCH -t 02:00:00
#SBATCH -J qmcpack-full-scale
#SBATCH -o slurm-%j.out
#SBATCH -e slurm-%j.err
#SBATCH -C nvme

QMCPACK_ROOT=$(pwd)

# Module setup matching compile.sh (based on official QMCPACK Frontier build script)
for module_name in PrgEnv-gnu PrgEnv-cray PrgEnv-amd PrgEnv-gnu-amd PrgEnv-cray-amd \
                   amd amd-mixed gcc gcc-mixed gcc-native cce cce-mixed rocm
do
  if module is-loaded $module_name 2>/dev/null ; then module unload $module_name; fi
done

module load PrgEnv-amd amd/6.4.2
module unload darshan-runtime
unset HIP_PATH
module unload cray-libsci
module load cray-fftw cray-hdf5-parallel
module load Core/25.03 cmake openblas/0.3.28 boost

# Score-P runtime configuration
export SCOREP_ROOT=$QMCPACK_ROOT/../../
export SCOREP_INSTALL=$SCOREP_ROOT/install
source $SCOREP_ROOT/setup-env.sh
source $SCOREP_ROOT/runs/setup-run-params.sh

# Restore clean LD_LIBRARY_PATH and prepend ROCm + Score-P paths
# Since we are using serial OpenBLAS, we can safely include ROCm's llvm/lib (which contains libomp.so)
# without triggering the OpenMP initialization segfault. This provides libflang.so needed by wrappers.
export LD_LIBRARY_PATH=/opt/rocm-6.4.2/lib:/opt/rocm-6.4.2/lib/llvm/lib:$SCOREP_INSTALL/lib:$SCOREP_INSTALL/rocm_smi_lib/lib:$SCOREP_INSTALL/papi/lib:$LD_LIBRARY_PATH

unset SCOREP_LIBWRAP_ENABLE
export SCOREP_FILTERING_FILE=qmcpack_filter.filt
export OMP_NUM_THREADS=4
export SCOREP_HIP_ENABLE='none'
export SCOREP_EXPERIMENT_DIRECTORY='experiments/full-scale-scorep-experiment'
mkdir -p $SCOREP_EXPERIMENT_DIRECTORY
export MPICH_GPU_SUPPORT_ENABLED=1
export OMP_TARGET_OFFLOAD=MANDATORY

echo "Starting execution..."
echo "LD_LIBRARY_PATH=$LD_LIBRARY_PATH"

unset SCOREP_LIBWRAP_ENABLE
export SCOREP_LIBWRAP_ENABLE=/lustre/orion/csc688/world-shared/scorep-amd/install/lib/libscorep_libwrap_rocblas.so,/lustre/orion/csc688/world-shared/scorep-amd/install/lib/libscorep_libwrap_rocsolver.so
export LD_PRELOAD=/lib64/libc.so.6:/lustre/orion/csc688/world-shared/scorep-amd/install/lib/libscorep_libwrap_rocblas.so:/lustre/orion/csc688/world-shared/scorep-amd/install/lib/libscorep_libwrap_rocsolver.so:$LD_PRELOAD


srun -N 128 -n 1024 -c7 --gpus-per-task=1 --gpu-bind=closest \
    ./build/bin/qmcpack \
    ./NiO-fcc-S128-dmc.xml