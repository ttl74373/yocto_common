# ==============================================================================
# KR260 Yocto Linux Image Setup & Build Script
# ==============================================================================

# Tell the computer where the Xilinx program files are saved
XILINX_TOOLS_PATH="/opt/Xilinx/Vivado/2024.2/settings64.sh"
# Check if the Xilinx settings file actually exists in that folder
if [ -f "$XILINX_TOOLS_PATH" ]; then
  # If it is there, turn on the Xilinx settings so the computer knows how to use them
  source "$XILINX_TOOLS_PATH"
else
  # If it is missing, print a warning message on the screen
  echo "WARNING: Vivado settings64.sh not found at $XILINX_TOOLS_PATH!"
fi

# Set the main folder name where all our Yocto files will live inside our user home folder
export DIR_KR260_YOCTO="${HOME}/kr260_yocto"
# Tell the computer the exact file path for our custom hardware design file (.xsa)
XSA_FILE_PATH="/home/randy/projects/yocto_common/Kria_KR260_boardaware3/scripts/design_1_wrapper.xsa"
# Check if that hardware design file actually exists on the hard drive
if [ -f "$XSA_FILE_PATH" ]; then
  # If it exists, convert it into a full absolute path so there are no mistakes
  XSA_FILE_PATH=$(realpath "$XSA_FILE_PATH")
fi
# Set the name of the Xilinx software version branch we want to download from GitHub
YOCTO_MANIFEST_BRANCH="rel-v2024.2"
# Set the official name of our specific circuit board type
MACHINE_NAME="kria-kr260"

# ==============================================================================
# Helper Functions
# ==============================================================================

# Create a helper tool function to build the hardware files first
function build_kria_kr260_boardaware3() {
  # Save our current starting folder location in a safe box
  local DIR_ORIGIN=$(pwd)
  # Make sure the common project folder variable is not empty
  if [ -z "$DIR_YOCTO_COMMON" ]; then
    # If it is empty, complain and stop here
    echo "❌ Error: DIR_YOCTO_COMMON is not defined."
    return 1
  fi
  # Walk into the folder where the hardware build scripts are kept
  cd "$DIR_YOCTO_COMMON/Kria_KR260_boardaware3/scripts" || { echo "❌ Error changing directory"; return 1; }
  # Print the current time, start a stopwatch, and run the hardware building tool
  date; time tclsh build_targets.tcl
  # Walk back to our original starting folder
  cd "$DIR_ORIGIN"
}

# Create a helper tool function to download and install computer programs needed to build Linux
function install_dependencies() {
  # Print a message saying we are starting step one
  echo ">>> Step 1: Installing Ubuntu Host Dependencies..."
  # Tell the computer to check for updates to its software list
  sudo apt-get update
  # Download and install a whole bunch of helper tools and compilers needed for building
  sudo apt-get install -y gawk wget git diffstat unzip texinfo gcc build-essential \
    chrpath socat cpio python3 python3-pip python3-pexpect xz-utils debianutils \
    iputils-ping python3-git python3-jinja2 libegl1-mesa libsdl1.2-dev pylint \
    xterm zstd libssl-dev bc rsync curl
  # Check if the special 'repo' download tool is already installed on the computer
  if ! command -v repo &> /dev/null; then
    # If it is missing, create a hidden folder called .bin in our home directory
    mkdir -p ~/.bin
    # Download the 'repo' tool from Google's servers and save it there
    curl https://storage.googleapis.com/git-repo-downloads/repo > ~/.bin/repo
    # Make the downloaded file executable so we can run it like a program
    chmod a+rx ~/.bin/repo
    # Temporarily add that folder to our search path so the computer can find it right now
    export PATH=~/.bin:$PATH
  fi
}

# Create a helper tool function to download all the Yocto code from GitHub
function init_and_sync_repo() {
  # Print a message saying we are starting step two
  echo ">>> Step 2: Initializing and Syncing Yocto Manifest..."
  # Save our current starting folder location in a safe box
  local DIR_ORIGIN=$(pwd)
  # Create our main Yocto project folder if it doesn't already exist
  mkdir -p "$DIR_KR260_YOCTO"
  # Move inside that new Yocto folder
  cd "$DIR_KR260_YOCTO" || { echo "❌ Error: Could not enter $DIR_KR260_YOCTO"; return 1; }
  # Measure how long it takes to download thousands of files from GitHub
  time (
    # Set up the folder to use Xilinx's special project tracker tool
    repo init -u https://github.com/Xilinx/yocto-manifests.git -b "$YOCTO_MANIFEST_BRANCH"
    # Download every single file and code piece required for the build
    repo sync
  )
  # Walk back to our original starting folder
  cd "$DIR_ORIGIN"
}

# Create a helper tool function to configure our build settings
function configure_build() {
  # Print a message saying we are starting step three
  echo ">>> Step 3: Configuring local.conf and XSA Integration..."
  # Save our current starting folder location in a safe box
  local DIR_ORIGIN=$(pwd)
  # Move inside our main Yocto project folder
  cd "$DIR_KR260_YOCTO" || { echo "❌ Error: Could not enter $DIR_KR260_YOCTO"; return 1; }
  # Check if the special setup script created by Xilinx is sitting in this folder
  if [ -f "setupsdk" ]; then
    # Run the setup script to get all environment variables ready for building
    source setupsdk
  else
    # If the file is missing, print an error and walk back out
    echo "❌ Error: 'setupsdk' not found in $DIR_KR260_YOCTO. Did repo sync complete?"
    cd "$DIR_ORIGIN"
    return 1
  fi
  # Check if the main configuration settings file exists
  if [ -f "conf/local.conf" ]; then
    # Check if our target machine name is already written inside that settings file
    if ! grep -q "$MACHINE_NAME" conf/local.conf; then
      # Add an empty line to the bottom of the file for neatness
      echo "" >> conf/local.conf
      # Add a comment title for our custom settings section
      echo "# === KR260 Custom Configuration ===" >> conf/local.conf
      # Tell Yocto which exact computer board we are building for
      echo "MACHINE = \"$MACHINE_NAME\"" >> conf/local.conf
      # Tell Yocto to look locally for hardware description files
      echo 'HDF_BASE = "file://"' >> conf/local.conf
      # Tell Yocto where our specific hardware wrapper file (.xsa) is located
      echo "HDF_PATH = \"$XSA_FILE_PATH\"" >> conf/local.conf
      # Automatically agree to Xilinx software licenses so the compiler doesn't stop
      echo 'LICENSE_FLAGS_ACCEPTED += "xilinx"' >> conf/local.conf
      # Print a happy message confirming we added the settings
      echo "✅ Added custom configurations to local.conf"
    fi
  else
    # Warn the user if the configuration file wasn't found where expected
    echo "⚠️ Warning: conf/local.conf not found. Ensure the build environment is initialized."
  fi
  # Walk back to our original starting folder
  cd "$DIR_ORIGIN"
}

# Create a helper tool function to actually compile the operating system image
function build_image() {
  # Print a message saying we are starting step four
  echo ">>> Step 4: Building the Yocto Image..."
  # Save our current starting folder location in a safe box
  local DIR_ORIGIN=$(pwd)
  # Move inside our main Yocto project folder
  cd "$DIR_KR260_YOCTO" || { echo "❌ Error: Could not enter $DIR_KR260_YOCTO"; return 1; }
  # Double-check that the Xilinx tool settings file is present
  if [ -f "$XILINX_TOOLS_PATH" ]; then
    # Turn on the Xilinx tool settings again to be safe
    source "$XILINX_TOOLS_PATH"
  else
    # Warn the user if it's missing
    echo "⚠️ WARNING: Xilinx tools settings64.sh not found at $XILINX_TOOLS_PATH!"
  fi
  # Run the setup script again to make sure our command shell knows about the builder
  if [ -f "setupsdk" ]; then
    source setupsdk
  fi
  # Use a stopwatch to time how many hours the heavy compilation takes
  time (
    # Optional: If you want to guarantee a pristine build environment for core packages
    # that frequently hit pseudo/tar tracking issues on new host distros:
    bitbake -c cleanall linux-libc-headers
    # Run your main build
    bitbake core-image-minimal
  )
  # Walk back to our original starting folder
  cd "$DIR_ORIGIN"
}

# Create a helper tool function to copy finished files to a network folder
function deploy_to_tftp() {
  # Set the name of the image we built
  local IMAGE="core-image-minimal"
  # Set the network server folder path where boot files need to go
  local TFTP_DIR="/var/lib/tftpboot/Kria_KR260_yocto"
  # Create that network server folder if it doesn't already exist using administrator power
  sudo mkdir -p "$TFTP_DIR"
  # Set the local build folder name
  local BUILD_DIR="build"
  # Set the exact path where Yocto stores the finished compiled files for our machine
  local DEPLOY_DIR="$DIR_KR260_YOCTO/$BUILD_DIR/tmp/deploy/images/$MACHINE_NAME"
  # Print a message saying we are copying files over
  echo "📦 Deploying build artifacts to TFTP server..."
  # Check if the folder with the finished files actually exists
  if [ -d "$DEPLOY_DIR" ]; then
    # Check if the individual kernel file named 'Image' is inside the folder
    if [ -f "$DEPLOY_DIR/Image" ]; then
      # Copy the kernel, device tree, and boot script files to the network server folder
      sudo cp -v "$DEPLOY_DIR"/{Image,system.dtb,boot.scr} "$TFTP_DIR"/
    # Otherwise, check if a combined image file named 'image.ub' is there instead
    elif [ -f "$DEPLOY_DIR/image.ub" ]; then
      # Copy the combined image and boot script files to the network server folder
      sudo cp -v "$DEPLOY_DIR"/{image.ub,boot.scr} "$TFTP_DIR"/
    else
      # Warn the user if neither file type could be found
      echo "⚠️ Warning: Standard kernel images not found in $DEPLOY_DIR. Check build outputs."
    fi
    # Print a success message
    echo "✅ Successfully deployed to PXE server!"
  else
    # Print an error message if the build folder doesn't exist yet
    echo "❌ Error: Deployment directory $DEPLOY_DIR does not exist. Build may have failed or hasn't run yet."
    return 1
  fi
}

# Create a master function to run all the setup and build steps one after another
function build_all() {
  # Build Vivado project
  build_kria_kr260_boardaware3
  # Run step one to install required computer programs
  install_dependencies
  # Run step two to download all the Yocto source files
  init_and_sync_repo
  # Run step three to configure local settings and add our hardware file
  configure_build
  # Run step four to compile the Linux operating system
  build_image
  # Run the final step to copy files to the network server
  deploy_to_tftp
  # Print a final success message telling the user where to find their files
  echo ">>> Build Complete! Images are located in $DIR_KR260_YOCTO/build/tmp/deploy/images/$MACHINE_NAME/"
}

# ==============================================================================
# Create SD Card Utility
# ==============================================================================

# Create a helper tool function to format and put files onto a physical SD card
function create_sdcard() {
  # Save our current starting folder location in a safe box
  local DIR_ORIGIN=$(pwd)
  # Make sure the common project folder variable is defined
  if [ -z "$DIR_YOCTO_COMMON" ]; then
    # Complain and stop if it is empty
    echo "❌ Error: DIR_YOCTO_COMMON is not defined."
    return 1
  fi
  # Move into the scripts folder where the SD card maker script lives
  cd "$DIR_YOCTO_COMMON/scripts" || { echo "❌ Error changing directory"; return 1; }
  # Check if the SD card script file actually exists
  if [ -f "./create_sdcard.sh" ]; then
    # Run the script to build the SD card
    ./create_sdcard.sh
  else
    # Print an error if the script file is missing
    echo "❌ Error: create_sdcard.sh script not found."
  fi
  # Walk back to our original starting folder
  cd "$DIR_ORIGIN"
}
