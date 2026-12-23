#include <linux/delay.h>
#include <linux/device.h>
#include <linux/dma-mapping.h>
#include <linux/errno.h>
#include <linux/fs.h>
#include <linux/io.h>
#include <linux/ioctl.h>
#include <linux/jiffies.h>
#include <linux/kernel.h>
#include <linux/miscdevice.h>
#include <linux/module.h>
#include <linux/types.h>
#include <linux/uaccess.h>

#define MPSOC_DMA_DEVICE_NAME "mpsoc_dma"
#define MPSOC_DMA_REG_SIZE 0x10000

#define MM2S_DMACR       0x00
#define MM2S_DMASR       0x04
#define MM2S_SA          0x18
#define MM2S_SA_MSB      0x1C
#define MM2S_LENGTH      0x28
#define S2MM_DMACR       0x30
#define S2MM_DMASR       0x34
#define S2MM_DA          0x48
#define S2MM_DA_MSB      0x4C
#define S2MM_LENGTH      0x58

#define DMACR_RS         0x00000001u
#define DMACR_IOC_IRQ    0x00001000u
#define DMASR_IOC_IRQ    0x00001000u
#define DMASR_ERR_MASK   0x000001F8u

#define MPSOC_DMA_MAX_BYTES (1u << 20)

struct mpsoc_dma_loopback_req {
    __u64 buf;
    __u32 len;
    __u32 status;
};

#define MPSOC_DMA_IOC_MAGIC 'M'
#define MPSOC_DMA_IOC_LOOPBACK _IOWR(MPSOC_DMA_IOC_MAGIC, 1, struct mpsoc_dma_loopback_req)

enum {
    MPSOC_DMA_OK = 0,
    MPSOC_DMA_ERR_TIMEOUT = 1,
    MPSOC_DMA_ERR_HW = 2,
    MPSOC_DMA_ERR_STATE = 3,
};

static unsigned long dma_base = 0x80030000;
module_param(dma_base, ulong, 0444);
MODULE_PARM_DESC(dma_base, "Physical base address of AXI DMA registers");

static void __iomem *dma_regs;
static struct device *dma_device;

static long mpsoc_dma_ioctl(struct file *file, unsigned int cmd, unsigned long arg)
{
    struct mpsoc_dma_loopback_req req;
    void __user *ubuf;
    void *kbuf;
    dma_addr_t dma_addr;
    unsigned long timeout;
    u32 mm2s_status;
    u32 s2mm_status;
    bool done = false;
    int rc = 0;

    if (cmd != MPSOC_DMA_IOC_LOOPBACK) {
        return -ENOTTY;
    }
    if (copy_from_user(&req, (void __user *)arg, sizeof(req))) {
        return -EFAULT;
    }
    if (req.len == 0 || req.len > MPSOC_DMA_MAX_BYTES || (req.len & 0x7u) != 0) {
        return -EINVAL;
    }

    ubuf = (void __user *)(unsigned long)req.buf;
    if (!access_ok(ubuf, req.len)) {
        return -EFAULT;
    }

    kbuf = dma_alloc_coherent(dma_device, req.len, &dma_addr, GFP_KERNEL);
    if (!kbuf) {
        return -ENOMEM;
    }
    if (copy_from_user(kbuf, ubuf, req.len)) {
        rc = -EFAULT;
        goto out_free;
    }

    req.status = MPSOC_DMA_ERR_STATE;

    writel(0, dma_regs + MM2S_DMACR);
    writel(0, dma_regs + S2MM_DMACR);
    writel(~0u, dma_regs + MM2S_DMASR);
    writel(~0u, dma_regs + S2MM_DMASR);

    writel(lower_32_bits(dma_addr), dma_regs + S2MM_DA);
    writel(upper_32_bits(dma_addr), dma_regs + S2MM_DA_MSB);
    writel(DMACR_RS | DMACR_IOC_IRQ, dma_regs + S2MM_DMACR);
    writel(req.len, dma_regs + S2MM_LENGTH);

    writel(lower_32_bits(dma_addr), dma_regs + MM2S_SA);
    writel(upper_32_bits(dma_addr), dma_regs + MM2S_SA_MSB);
    writel(DMACR_RS | DMACR_IOC_IRQ, dma_regs + MM2S_DMACR);
    writel(req.len, dma_regs + MM2S_LENGTH);

    timeout = jiffies + msecs_to_jiffies(2000);
    while (time_before(jiffies, timeout)) {
        mm2s_status = readl(dma_regs + MM2S_DMASR);
        s2mm_status = readl(dma_regs + S2MM_DMASR);
        if ((mm2s_status & DMASR_ERR_MASK) || (s2mm_status & DMASR_ERR_MASK)) {
            req.status = MPSOC_DMA_ERR_HW;
            rc = -EIO;
            done = true;
            break;
        }
        if ((mm2s_status & DMASR_IOC_IRQ) && (s2mm_status & DMASR_IOC_IRQ)) {
            req.status = MPSOC_DMA_OK;
            done = true;
            break;
        }
        usleep_range(100, 200);
    }

    writel(0, dma_regs + MM2S_DMACR);
    writel(0, dma_regs + S2MM_DMACR);
    writel(DMASR_IOC_IRQ | DMASR_ERR_MASK, dma_regs + MM2S_DMASR);
    writel(DMASR_IOC_IRQ | DMASR_ERR_MASK, dma_regs + S2MM_DMASR);

    if (!done) {
        req.status = MPSOC_DMA_ERR_TIMEOUT;
        rc = -ETIMEDOUT;
        goto out_copy_req;
    }
    if (rc != 0) {
        goto out_copy_req;
    }
    if (copy_to_user(ubuf, kbuf, req.len)) {
        rc = -EFAULT;
    }

out_copy_req:
    if (copy_to_user((void __user *)arg, &req, sizeof(req)) && rc == 0) {
        rc = -EFAULT;
    }
out_free:
    dma_free_coherent(dma_device, req.len, kbuf, dma_addr);
    return rc;
}

static const struct file_operations mpsoc_dma_fops = {
    .owner = THIS_MODULE,
    .unlocked_ioctl = mpsoc_dma_ioctl,
};

static struct miscdevice mpsoc_dma_misc = {
    .minor = MISC_DYNAMIC_MINOR,
    .name = MPSOC_DMA_DEVICE_NAME,
    .fops = &mpsoc_dma_fops,
    .mode = 0666,
};

static int __init mpsoc_dma_init(void)
{
    int rc;

    dma_regs = ioremap(dma_base, MPSOC_DMA_REG_SIZE);
    if (!dma_regs) {
        pr_err("mpsoc_dma: ioremap failed for 0x%lx\n", dma_base);
        return -ENOMEM;
    }

    dma_device = root_device_register("mpsoc_dma");
    if (IS_ERR(dma_device)) {
        rc = PTR_ERR(dma_device);
        iounmap(dma_regs);
        return rc;
    }
    rc = dma_set_mask_and_coherent(dma_device, DMA_BIT_MASK(32));
    if (rc) {
        pr_err("mpsoc_dma: dma_set_mask_and_coherent failed: %d\n", rc);
        root_device_unregister(dma_device);
        iounmap(dma_regs);
        return rc;
    }

    rc = misc_register(&mpsoc_dma_misc);
    if (rc) {
        pr_err("mpsoc_dma: misc_register failed: %d\n", rc);
        root_device_unregister(dma_device);
        iounmap(dma_regs);
        return rc;
    }

    pr_info("mpsoc_dma: loaded regs=0x%lx device=/dev/%s\n",
            dma_base, MPSOC_DMA_DEVICE_NAME);
    return 0;
}

static void __exit mpsoc_dma_exit(void)
{
    misc_deregister(&mpsoc_dma_misc);
    root_device_unregister(dma_device);
    iounmap(dma_regs);
    pr_info("mpsoc_dma: unloaded\n");
}

module_init(mpsoc_dma_init);
module_exit(mpsoc_dma_exit);

MODULE_LICENSE("Dual MIT/GPL");
MODULE_AUTHOR("yocto_common");
MODULE_DESCRIPTION("AXI DMA loopback helper for mpsoc-hello");
