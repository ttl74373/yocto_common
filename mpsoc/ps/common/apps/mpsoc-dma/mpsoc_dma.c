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
#include <linux/of.h>
#include <linux/of_address.h>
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
#define DMACR_RESET      0x00000004u
#define DMASR_HALTED     0x00000001u
#define DMASR_IOC_IRQ    0x00001000u
#define DMASR_ERR_MASK   0x00008FF0u

#define MPSOC_DMA_MAX_BYTES (1u << 20)
#define MPSOC_DMA_MAX_XFER ((1u << 14) - 8u)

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

static unsigned long dma_base;
module_param(dma_base, ulong, 0444);
MODULE_PARM_DESC(dma_base, "Physical base override for AXI DMA registers (default: from device tree)");

static size_t dma_reg_size = MPSOC_DMA_REG_SIZE;
static void __iomem *dma_regs;
static struct device *dma_device;

static int mpsoc_dma_resolve_base(void)
{
    static const char *const compatibles[] = {
        "xlnx,axi-dma-7.1",
        "xlnx,axi-dma-1.00.a",
        "xlnx,axi-dma",
    };
    struct device_node *np;
    struct resource res;
    resource_size_t res_size;
    int rc;
    size_t i;

    if (dma_base)
        return 0;

    for (i = 0; i < ARRAY_SIZE(compatibles); ++i) {
        np = of_find_compatible_node(NULL, NULL, compatibles[i]);
        if (!np)
            continue;

        rc = of_address_to_resource(np, 0, &res);
        if (rc) {
            pr_err("mpsoc_dma: failed to read reg on %pOF: %d\n", np, rc);
            of_node_put(np);
            return rc;
        }

        dma_base = (unsigned long)res.start;
        res_size = resource_size(&res);
        if (res_size > 0)
            dma_reg_size = (size_t)res_size;
        pr_info("mpsoc_dma: using DT node %pOF regs=0x%lx size=0x%zx\n",
                np, dma_base, dma_reg_size);
        of_node_put(np);
        return 0;
    }

    pr_err("mpsoc_dma: no AXI DMA node found in device tree; pass dma_base=0x... to override\n");
    return -ENODEV;
}

static int dma_reset_channel(void __iomem *base, u32 cr_off, u32 sr_off)
{
    int i;

    writel(0, dma_regs + cr_off);
    for (i = 0; i < 1000; ++i) {
        if (readl(dma_regs + sr_off) & DMASR_HALTED)
            break;
        udelay(10);
    }
    writel(DMACR_RESET, dma_regs + cr_off);
    for (i = 0; i < 1000; ++i) {
        if (!(readl(dma_regs + cr_off) & DMACR_RESET))
            break;
        udelay(10);
    }
    writel(DMASR_IOC_IRQ | DMASR_ERR_MASK, dma_regs + sr_off);
    if (i == 1000)
        return -EIO;
    return 0;
}

static int dma_start_channel(void __iomem *base, u32 cr_off, u32 sr_off,
                             u32 addr_off, u32 addr_msb_off, u32 len_off,
                             dma_addr_t addr, u32 len)
{
    int i;

    writel(DMACR_RS, dma_regs + cr_off);
    for (i = 0; i < 1000; ++i) {
        if (!(readl(dma_regs + sr_off) & DMASR_HALTED))
            break;
        udelay(10);
    }
    if (i == 1000)
        return -EIO;

    writel(lower_32_bits(addr), dma_regs + addr_off);
    writel(upper_32_bits(addr), dma_regs + addr_msb_off);
    writel(len, dma_regs + len_off);
    return 0;
}

static long mpsoc_dma_ioctl(struct file *file, unsigned int cmd, unsigned long arg)
{
    struct mpsoc_dma_loopback_req req;
    void __user *ubuf;
    void *src;
    void *dst;
    dma_addr_t src_dma;
    dma_addr_t dst_dma;
    unsigned long timeout;
    u32 off;
    u32 chunk;
    u32 mm2s_status;
    u32 s2mm_status;
    bool done;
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

    src = dma_alloc_coherent(dma_device, req.len, &src_dma, GFP_KERNEL);
    if (!src) {
        return -ENOMEM;
    }
    dst = dma_alloc_coherent(dma_device, req.len, &dst_dma, GFP_KERNEL);
    if (!dst) {
        dma_free_coherent(dma_device, req.len, src, src_dma);
        return -ENOMEM;
    }
    if (copy_from_user(src, ubuf, req.len)) {
        rc = -EFAULT;
        goto out_free;
    }
    memset(dst, 0, req.len);

    for (off = 0; off < req.len; off += chunk) {
        chunk = min_t(u32, req.len - off, MPSOC_DMA_MAX_XFER);
        rc = dma_reset_channel(dma_regs, MM2S_DMACR, MM2S_DMASR);
        if (rc)
            goto out_stop;
        rc = dma_reset_channel(dma_regs, S2MM_DMACR, S2MM_DMASR);
        if (rc)
            goto out_stop;

        rc = dma_start_channel(dma_regs, S2MM_DMACR, S2MM_DMASR,
                               S2MM_DA, S2MM_DA_MSB, S2MM_LENGTH,
                               dst_dma + off, chunk);
        if (rc)
            goto out_stop;

        rc = dma_start_channel(dma_regs, MM2S_DMACR, MM2S_DMASR,
                               MM2S_SA, MM2S_SA_MSB, MM2S_LENGTH,
                               src_dma + off, chunk);
        if (rc)
            goto out_stop;

        done = false;
        timeout = jiffies + msecs_to_jiffies(2000);
        while (time_before(jiffies, timeout)) {
            mm2s_status = readl(dma_regs + MM2S_DMASR);
            s2mm_status = readl(dma_regs + S2MM_DMASR);
            if ((mm2s_status & DMASR_ERR_MASK) || (s2mm_status & DMASR_ERR_MASK)) {
                pr_info("mpsoc_dma: DMA error off=%u MM2S_DMASR=0x%08x S2MM_DMASR=0x%08x\n",
                        off, mm2s_status, s2mm_status);
                req.status = MPSOC_DMA_ERR_HW;
                rc = -EIO;
                done = true;
                break;
            }
            if ((mm2s_status & DMASR_IOC_IRQ) && (s2mm_status & DMASR_IOC_IRQ)) {
                done = true;
                break;
            }
            usleep_range(100, 200);
        }

        if (!done) {
            mm2s_status = readl(dma_regs + MM2S_DMASR);
            s2mm_status = readl(dma_regs + S2MM_DMASR);
            pr_info("mpsoc_dma: timeout off=%u src=0x%llx dst=0x%llx len=%u MM2S_DMASR=0x%08x S2MM_DMASR=0x%08x\n",
                    off, (unsigned long long)src_dma, (unsigned long long)dst_dma,
                    req.len, mm2s_status, s2mm_status);
            req.status = MPSOC_DMA_ERR_TIMEOUT;
            rc = -ETIMEDOUT;
            goto out_stop;
        }
    }
    req.status = MPSOC_DMA_OK;

out_stop:
    writel(0, dma_regs + MM2S_DMACR);
    writel(0, dma_regs + S2MM_DMACR);
    writel(DMASR_IOC_IRQ | DMASR_ERR_MASK, dma_regs + MM2S_DMASR);
    writel(DMASR_IOC_IRQ | DMASR_ERR_MASK, dma_regs + S2MM_DMASR);

    if (rc == 0 && copy_to_user(ubuf, dst, req.len)) {
        rc = -EFAULT;
    }

out_free:
    if (copy_to_user((void __user *)arg, &req, sizeof(req)) && rc == 0) {
        rc = -EFAULT;
    }
    dma_free_coherent(dma_device, req.len, dst, dst_dma);
    dma_free_coherent(dma_device, req.len, src, src_dma);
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

    rc = mpsoc_dma_resolve_base();
    if (rc)
        return rc;

    dma_regs = ioremap(dma_base, dma_reg_size);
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
    dma_device->dma_mask = &dma_device->coherent_dma_mask;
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

    pr_info("mpsoc_dma: loaded regs=0x%lx size=0x%zx device=/dev/%s\n",
            dma_base, dma_reg_size, MPSOC_DMA_DEVICE_NAME);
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
