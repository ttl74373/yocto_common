Here are the complete instructions and the accompanying setup script for building a Yocto Linux image for the AMD/Xilinx Kria KR260 utilizing Vivado 2024.2.
Part 1: Yocto Build Instructions for KR260 (Ubuntu Workstation)

These instructions assume you are running a supported Ubuntu Linux distribution (e.g., 22.04 LTS) and that your .xsa file is ready.
### Install Host Dependencies

Yocto requires several host packages to build an image successfully. Open a terminal and install the essential build tools:
```
sudo apt-get update
sudo apt-get install -y gawk wget git diffstat unzip texinfo gcc build-essential \
chrpath socat cpio python3 python3-pip python3-pexpect xz-utils debianutils \
iputils-ping python3-git python3-jinja2 libegl1-mesa libsdl1.2-dev pylint xterm \
zstd libssl-dev bc rsync curl
```
### Install the repo Tool

Xilinx manages its Yocto layers using the Google repo tool.
```
mkdir -p ~/.bin
curl https://storage.googleapis.com/git-repo-downloads/repo > ~/.bin/repo
chmod a+rx ~/.bin/repo
echo 'export PATH=~/.bin:$PATH' >> ~/.bashrc
source ~/.bashrc
```
### Initialize and Sync the Yocto Manifest

Create your project directory and initialize the Yocto manifest for the Xilinx 2024.2 release.
```
mkdir -p $DIR_YOCTO_COMMON/kr260_yocto
cd $DIR_YOCTO_COMMON/kr260_yocto
repo init -u https://github.com/Xilinx/yocto-manifests.git -b rel-v2024.2
repo sync
```
### Configure the Build Environment

Run the environment setup script. This will initialize the BitBake environment and place you in the build directory.
```
source setupsdk
```
### Configure local.conf for the KR260 and Custom .xsa

You need to tell Yocto which machine to target and where to find your custom hardware description. 

In the generated build/conf/local.conf, append the following.
This file is your local configuration file and is where all local user settings
are placed.
```
# In build/conf/local.conf uncomment the following for kr260 Robotics Kit
MACHINE = "k26-smk-kr"
# Add this
HDF_BASE = "file://" 
HDF_PATH = "/home/randy/projects/yocto_common/Kria_KR260_boardaware3/scripts/design_1_wrapper.xsa"
```
Note: Because meta-xilinx-tools extracts the XSA to build the First Stage Bootloader (FSBL) and Platform Management Unit (PMU) firmware, you must have your Xilinx tools (Vitis/Vivado 2024.2) sourced in your terminal before running the build.
### Build the Image

Once configured, use BitBake to build your target image (e.g., a minimal core image or a full Xilinx image):
For a completely fresh Yocto project (a "clean build"), running `bitbake core-image-minimal` for a Xilinx architecture 
typically takes anywhere from 1.5 to 4 hours to complete.
```
# Run entire thing
date; time bitbake core-image-minimal 
```
If all goes well you'll see this
```
Sstate summary: Wanted 1224 Local 1 Mirrors 0 Missed 1223 Current 1500 (0% match, 55% complete)
Initialising tasks: 100% |#########################################| Time: 0:00:04
NOTE: Executing Tasks
NOTE: Tasks Summary: Attempted 5790 tasks of which 3220 didn't need to be rerun and all succeeded.

Summary: There was 1 WARNING message.

real  134m24.698s
user  0m36.566s
sys 0m4.929s

$ 
```
### Create SD card
```
setupProj_yocto_common
create_sd_card
```
Install in kr260, connect Eth to lower right (TODO, why not upper, that didn't work) and serial cable and power cycle

### Serial
```
sudo minicom -D /dev/ttyUSB1
```
### Update eth ip and test ping
* During boot hit enter to get into uboot
```
sudo ip addr add 192.168.0.50/24 dev eth0
sudo ip link set eth0 up
reset
```
### Add ssh
* Add the following to `build/conf/local.conf`
```
EXTRA_IMAGE_FEATURES += "ssh-server-dropbear"
```






### Setup NFS Server on Ubuntu
* 1. Install the server
```
sudo apt install nfs-kernel-server
```
* 2. Create a landing zone and unpack your Yocto rootfs tarball
```
DIR_KR260_YOCTO=${HOME}/kr260_yocto
cd ${DIR_KR260_YOCTO}/build/tmp/deploy/images/k26-smk-kr
sudo mkdir -p /srv/nfs/kr260_rootfs
sudo tar -xvf core-image-minimal-k26-smk-kr.rootfs.tar.gz -C /srv/nfs/kr260_rootfs/
```
* 3. Export the folder by adding this line to /etc/exports
* (Replace with your actual subnet or specific target IP)
```
/srv/nfs/kr260_rootfs  192.168.0.50(rw,no_root_squash,no_subtree_check,sync)
```
# 4. Restart the service
```
sudo systemctl restart nfs-kernel-server
```