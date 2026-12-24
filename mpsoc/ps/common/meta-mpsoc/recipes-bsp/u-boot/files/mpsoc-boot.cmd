# MPSOC U-Boot script for booting from the SD/USB boot partition.
# U-Boot's distro boot sets devtype/devnum/distro_bootpart before sourcing
# this script.

if test -e ${devtype} ${devnum}:${distro_bootpart} /@@MPSOC_QSPI_UPDATE_NAME@@; then
	# One-shot QSPI firmware update. Write the staged image to the Image A
	# slot (Kria factory lock keeps sector 0 and other regions read-only),
	# delete the marker, and reset. The next boot uses the new firmware.
	echo "=== Found @@MPSOC_QSPI_UPDATE_NAME@@: updating QSPI boot firmware ==="
	if fatload ${devtype} ${devnum}:${distro_bootpart} 0x10000000 @@MPSOC_QSPI_UPDATE_NAME@@; then
		if sf probe 0 0 0; then
			# Some QSPI parts ship with block-protect bits set.
			sf protect unlock 0 @@MPSOC_QSPI_FLASH_SIZE@@
			if sf erase @@MPSOC_QSPI_UPDATE_OFFSET@@ @@MPSOC_QSPI_ERASE_SIZE@@; then
				if sf write 0x10000000 @@MPSOC_QSPI_UPDATE_OFFSET@@ ${filesize}; then
					echo "QSPI boot firmware written"
					if fatrm ${devtype} ${devnum}:${distro_bootpart} @@MPSOC_QSPI_UPDATE_NAME@@; then
						echo "QSPI update complete; resetting"
						reset
					else
						echo "ERROR: QSPI updated but could not delete @@MPSOC_QSPI_UPDATE_NAME@@; delete it manually and reset"
					fi
				else
					echo "ERROR: failed to write QSPI boot firmware; not booting Linux"
				fi
			else
				echo "ERROR: failed to erase QSPI flash; not booting Linux"
			fi
		else
			echo "ERROR: sf probe failed; not booting Linux"
		fi
	else
		echo "ERROR: failed to load @@MPSOC_QSPI_UPDATE_NAME@@; not booting Linux"
	fi
else
	# If the boot firmware (BOOT.bin) does not include the bitstream, program
	# it here before booting Linux. The Linux device tree describes the PL AXI
	# peripherals, so booting with an unprogrammed PL faults the AXI bus.
	if test -e ${devtype} ${devnum}:${distro_bootpart} /@@MPSOC_BITSTREAM@@; then
		if fatload ${devtype} ${devnum}:${distro_bootpart} 0x04000000 @@MPSOC_BITSTREAM@@ && fpga loadb 0 0x04000000 ${filesize}; then
			echo "Programmed PL bitstream @@MPSOC_BITSTREAM@@"
		else
			echo "WARNING: could not program PL bitstream @@MPSOC_BITSTREAM@@ (continuing; it may already be configured by BOOT.bin)"
		fi
	fi

	if test "${devtype}" = "usb"; then
		setenv mpsoc_bootdev sda;
	else
		setenv mpsoc_bootdev mmcblk${devnum}p;
	fi

	fatload ${devtype} ${devnum}:${distro_bootpart} 0x00200000 @@MPSOC_KERNEL_IMAGE@@
	fatload ${devtype} ${devnum}:${distro_bootpart} 0x00100000 @@MPSOC_DTB@@

	fdt addr 0x00100000
	fdt get value bootargs /chosen bootargs
	setenv bootargs ${bootargs} root=/dev/${mpsoc_bootdev}2 ro rootwait
	booti 0x00200000 - 0x00100000
fi
