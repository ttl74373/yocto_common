#!/bin/bash

echo Please insert SD card and press enter
read varname
if grep -qs '/dev/sdc' /proc/mounts; then
    sudo umount /dev/sdc*
else
    :
fi
echo "Copying (Note these may take several minutes)..."
cd ${DIR_KR260_YOCTO}/build/tmp/deploy/images/k26-smk-kr
# date;time sudo dd if=core-image-minimal-k26-smk-kr.rootfs-20260703222302.wic of=/dev/sdc bs=4M status=progress
date;time sudo dd if=core-image-minimal-k26-smk-kr.rootfs.wic of=/dev/sdc bs=4M status=progress
date;time sync
echo Please remove SD card and put into system