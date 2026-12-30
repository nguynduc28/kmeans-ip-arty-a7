
#ifndef KMEANS_IP_H
#define KMEANS_IP_H


/****************** Include Files ********************/
#include "xil_types.h"
#include "xstatus.h"

#define KMEANS_IP_S00_AXI_SLV_REG0_OFFSET 0
#define KMEANS_IP_S00_AXI_SLV_REG1_OFFSET 4
#define KMEANS_IP_S00_AXI_SLV_REG2_OFFSET 8
#define KMEANS_IP_S00_AXI_SLV_REG3_OFFSET 12

/* Hardware ML K-Means Register Map */
#define KMEANS_REG_CENTROID0    0x00U
#define KMEANS_REG_CENTROID1    0x04U
#define KMEANS_REG_CENTROID2    0x08U
#define KMEANS_REG_CENTROID3    0x0CU
#define KMEANS_REG_CTRL         0x10U
#define KMEANS_REG_POINT_IN     0x14U
#define KMEANS_REG_RESULT       0x18U
#define KMEANS_REG_MIN_DIST2    0x1CU
#define KMEANS_REG_SUM_X0       0x20U
#define KMEANS_REG_SUM_Y0       0x24U
#define KMEANS_REG_CNT0         0x28U
#define KMEANS_REG_SUM_X1       0x2CU
#define KMEANS_REG_SUM_Y1       0x30U
#define KMEANS_REG_CNT1         0x34U
#define KMEANS_REG_SUM_X2       0x38U
#define KMEANS_REG_SUM_Y2       0x3CU
#define KMEANS_REG_CNT2         0x40U
#define KMEANS_REG_SUM_X3       0x44U
#define KMEANS_REG_SUM_Y3       0x48U
#define KMEANS_REG_CNT3         0x4CU
#define KMEANS_REG_TOTAL_PTS    0x50U
#define KMEANS_REG_DIST2_0      0x54U
#define KMEANS_REG_DIST2_1      0x58U
#define KMEANS_REG_DIST2_2      0x5CU
#define KMEANS_REG_DIST2_3      0x60U

#define KMEANS_CTRL_ACC_EN      0x01U
#define KMEANS_CTRL_CLEAR_ACC   0x02U


/**************************** Type Definitions *****************************/
/**
 *
 * Write a value to a KMEANS_IP register. A 32 bit write is performed.
 * If the component is implemented in a smaller width, only the least
 * significant data is written.
 *
 * @param   BaseAddress is the base address of the KMEANS_IPdevice.
 * @param   RegOffset is the register offset from the base to write to.
 * @param   Data is the data written to the register.
 *
 * @return  None.
 *
 * @note
 * C-style signature:
 * 	void KMEANS_IP_mWriteReg(u32 BaseAddress, unsigned RegOffset, u32 Data)
 *
 */
#define KMEANS_IP_mWriteReg(BaseAddress, RegOffset, Data) \
  	Xil_Out32((BaseAddress) + (RegOffset), (u32)(Data))

/**
 *
 * Read a value from a KMEANS_IP register. A 32 bit read is performed.
 * If the component is implemented in a smaller width, only the least
 * significant data is read from the register. The most significant data
 * will be read as 0.
 *
 * @param   BaseAddress is the base address of the KMEANS_IP device.
 * @param   RegOffset is the register offset from the base to write to.
 *
 * @return  Data is the data from the register.
 *
 * @note
 * C-style signature:
 * 	u32 KMEANS_IP_mReadReg(u32 BaseAddress, unsigned RegOffset)
 *
 */
#define KMEANS_IP_mReadReg(BaseAddress, RegOffset) \
    Xil_In32((BaseAddress) + (RegOffset))

/************************** Function Prototypes ****************************/
/**
 *
 * Run a self-test on the driver/device. Note this may be a destructive test if
 * resets of the device are performed.
 *
 * If the hardware system is not built correctly, this function may never
 * return to the caller.
 *
 * @param   baseaddr_p is the base address of the KMEANS_IP instance to be worked on.
 *
 * @return
 *
 *    - XST_SUCCESS   if all self-test code passed
 *    - XST_FAILURE   if any self-test code failed
 *
 * @note    Caching must be turned off for this function to work.
 * @note    Self test may fail if data memory and device are not on the same bus.
 *
 */
XStatus KMEANS_IP_Reg_SelfTest(void * baseaddr_p);

#endif // KMEANS_IP_H
