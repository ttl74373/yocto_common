# Point to vivado and petalinux tool install
source /opt/Xilinx/Vivado/2024.2/.settings64-Vivado.sh
# source /opt/PetaLinux/settings.sh # deprecated, so don't use?

# NOTE yocto build area is kept outside project repo's dir structure
# and in a centralized location as recommended by docs
# TODO figure out how to use with multiple project repos on the same server
export DIR_KR260_YOCTO=${HOME}/kr260_yocto

# # Upgrade PetaLinux eSDK
# # The BSPs for the Kria KR260 and KV260 require the Update1 to be applied 
# # to PetaLinux, otherwise the project will not build correctly (if at all).
# # Start be sourcing the PetaLinux tools in the host machine environment.
# # And upgrade the PetaLinux eSDK with Update1:
# # petalinux-upgrade -u http://petalinux.xilinx.com/sswreleases/rel-v2022/sdkupdate/2022.1_update1/ -p "aarch64" --wget-args "--wait 1 -nH --cut-dirs=4"

function build_kria_kr260_boardaware3() {
  local DIR_ORIGIN=$(pwd)
  cd $DIR_YOCTO_COMMON/Kria_KR260_boardaware3/scripts
  date;time tclsh build_targets.tcl
  cd $DIR_ORIGIN
}

# ==============================================================================
# KR260 Yocto Linux Image Setup & Build Script
# ==============================================================================

# Variables
XSA_FILE_PATH="$DIR_YOCTO_COMMON/Kria_KR260_boardaware3/scripts/design_1_wrapper.xsa" # UPDATE THIS PATH
XILINX_TOOLS_PATH="/opt/Xilinx/Vivado/2024.2/settings64.sh" # UPDATE THIS PATH
YOCTO_MANIFEST_BRANCH="rel-v2024.2"

# Ensure absolute path is used for XSA
XSA_FILE_PATH=$(realpath $XSA_FILE_PATH)

function install_dependencies() {
  echo ">>> Step 1: Installing Ubuntu Host Dependencies..."
  sudo apt-get update
  sudo apt-get install -y gawk wget git diffstat unzip texinfo gcc build-essential \
    chrpath socat cpio python3 python3-pip python3-pexpect xz-utils debianutils \
    iputils-ping python3-git python3-jinja2 libegl1-mesa libsdl1.2-dev pylint \
    xterm zstd libssl-dev bc rsync curl
  # Install repo tool if not present
  if ! command -v repo &> /dev/null; then
    mkdir -p ~/.bin
    curl https://storage.googleapis.com/git-repo-downloads/repo > ~/.bin/repo
    chmod a+rx ~/.bin/repo
    export PATH=~/.bin:$PATH
  fi
}

function init_and_sync_repo() {
  echo ">>> Step 2: Initializing and Syncing Yocto Manifest..."
  local DIR_ORIGIN=$(pwd)
  mkdir -p $DIR_KR260_YOCTO
  cd $DIR_KR260_YOCTO
  time (
    repo init -u https://github.com/Xilinx/yocto-manifests.git -b $YOCTO_MANIFEST_BRANCH
    repo sync
  )
  cd $DIR_ORIGIN
}

function configure_build() {
  echo ">>> Step 3: Configuring local.conf and XSA Integration..."
  local DIR_ORIGIN=$(pwd)
  cd $DIR_KR260_YOCTO
  # Source the environment (this drops us into the build dir, usually 'build')
  source setupsdk
  # Append machine and XSA configurations to local.conf
  if ! grep -q "kria-kr260" conf/local.conf; then
    echo "" >> conf/local.conf
    echo "# === KR260 Custom Configuration ===" >> conf/local.conf
    echo 'MACHINE = "kria-kr260"' >> conf/local.conf
    echo 'HDF_BASE = "file://"' >> conf/local.conf
    echo "HDF_PATH = \"$XSA_FILE_PATH\"" >> conf/local.conf
    echo 'LICENSE_FLAGS_ACCEPTED += "xilinx"' >> conf/local.conf
  fi
  cd $DIR_ORIGIN
}

function build_image() {
  echo ">>> Step 4: Building the Yocto Image..."
  local DIR_ORIGIN=$(pwd)
  cd $DIR_KR260_YOCTO
  # We must source Xilinx tools so meta-xilinx-tools can generate boot components
  if [ -f "$XILINX_TOOLS_PATH" ]; then
    source $XILINX_TOOLS_PATH
  else
    echo "WARNING: Xilinx tools settings64.sh not found at $XILINX_TOOLS_PATH!"
    echo "The build may fail if FSBL/PMU generation requires them."
  fi
  source setupsdk
  time (
    bitbake core-image-minimal
  )
  cd $DIR_ORIGIN
}

# date; time bitbake core-image-minimal 
function build_yocto() {
  IMAGE="core-image-minimal"
  TFTP_DIR="/var/lib/tftpboot/Kria_KR260_yocto"
  sudo mkdir -p $TFTP_DIR
  BUILD_DIR="build"
  DEPLOY_DIR="$DIR_KR260_YOCTO/$BUILD_DIR/tmp/deploy/images/k26-smk-kr"
  echo "🚀 Setting up Yocto environment..."
  # Source the Yocto environment script
  # source sources/poky/oe-init-build-env $BUILD_DIR
  echo "🔨 Starting BitBake build for $IMAGE..."
  # date; time bitbake $IMAGE
  echo "📦 Deploying build artifacts to TFTP..."
  if [ -d "$TFTP_DIR" ]; then
    # cp -v $DEPLOY_DIR/{image.ub,boot.scr} $TFTP_DIR/
    sudo cp -v $DEPLOY_DIR/{Image,system.dtb,boot.scr} $TFTP_DIR/
    echo "✅ Successfully deployed to PXE server!"
  else
    echo "❌ Error: $TFTP_DIR does not exist or is not writable."
    # exit 1
  fi
}

# Build yocto from scratch
function build_all_yocto() {
  install_dependencies
  init_and_sync_repo
  configure_build
  build_image
  echo ">>> Build Complete! Images are located in $DIR_KR260_YOCTO/build/tmp/deploy/images/kria-kr260/"
}

# Build vivado from scratch
function build_all_vivado() {
  build_kria_kr260_boardaware3
}

# Build everything from scratch
function build_all() {
  build_all_vivado
  build_all_yocto
}

# ==============================================================================
# Create SD card
# ==============================================================================

# Create sdcard.
function create_sdcard() {
  local DIR_ORIGIN=$(pwd)
  cd $DIR_YOCTO_COMMON/scripts
  ./create_sdcard.sh
  cd $DIR_ORIGIN
}
