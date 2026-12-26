
#include "platform.h"
#include "xil_printf.h"
#include "xil_io.h"
#include <stdint.h>

#define BASE 0x44A00000U
#define CONTROL 0x00
#define STATUS 0x04
#define X_INPUT 0x08
#define Y_INPUT 0x0C
#define ANGLE_INPUT 0x10
#define X_OUTPUT 0x14
#define Y_OUTPUT 0x18
#define ANGLE_OUTPUT 0x1C
#define CYCLE_COUNT 0x20

#define Q28 268435456
#define PI 843314856
#define HALF_PI 421657428
#define TIMEOUT 1000000U

extern char inbyte(void);

static const int32_t angles[20] = {
    210828714,124459457,65760959,33381289,
    16755421,8385878,4193962,2097109,
    1048570,524287,262143,131071,
    65535,32767,16383,8191,
    4095,2047,1024,511
};

/* Software reference extended with range
   reduction and gain correction. */
static void reference(int32_t x, int32_t y,
                      int32_t z, int32_t *xo,
                      int32_t *yo, int32_t *zo)
{
    int32_t t;
    int i;

    if (z > HALF_PI) {
        x = -x;
        y = -y;
        z -= PI;
    } else if (z < -HALF_PI) {
        x = -x;
        y = -y;
        z += PI;
    }

    for (i = 0; i < 20; i++) {
        if (z > 0) {
            t = x - (y >> i);
            y = y + (x >> i);
            x = t;
            z -= angles[i];
        } else {
            t = x + (y >> i);
            y = y - (x >> i);
            x = t;
            z += angles[i];
        }
    }

    *xo = (int32_t)(((int64_t)x * 163008218LL
                   + 134217728LL) >> 28);
    *yo = (int32_t)(((int64_t)y * 163008218LL
                   + 134217728LL) >> 28);
    *zo = z;
}

/* Read a signed integer from UART. */
static int32_t read_int(void)
{
    int32_t value = 0;
    int sign = 1;
    int started = 0;
    char c;

    while (1) {
        c = inbyte();

        if (c == '\r' || c == '\n') {
            if (started)
                break;
            continue;
        }

        if (c == '-' && !started) {
            sign = -1;
            started = 1;
            xil_printf("-");
        } else if (c >= '0' && c <= '9') {
            if (value <= 10000000) {
                value = value * 10 + (c - '0');
                started = 1;
                xil_printf("%c", c);
            }
        }
    }

    xil_printf("\r\n");
    return sign * value;
}

/* Display Q4.28 with six decimal places. */
static void print_fixed(int32_t value)
{
    uint32_t mag;
    uint32_t whole, frac;

    if (value < 0) {
        xil_printf("-");
        mag = (uint32_t)(-(int64_t)value);
    } else {
        mag = (uint32_t)value;
    }

    whole = mag >> 28;
    frac = (uint32_t)(((uint64_t)
           (mag & 0x0FFFFFFFU) * 1000000U) >> 28);

    xil_printf("%d.", whole);

    if (frac < 100000) xil_printf("0");
    if (frac < 10000)  xil_printf("0");
    if (frac < 1000)   xil_printf("0");
    if (frac < 100)    xil_printf("0");
    if (frac < 10)     xil_printf("0");

    xil_printf("%d", frac);
}

static int run_test(int32_t x, int32_t y,
                    int32_t angle)
{
    int32_t xo, yo, zo;
    int32_t rx, ry, rz;
    uint32_t cycles;
    uint32_t timeout = TIMEOUT;

    reference(x, y, angle, &rx, &ry, &rz);

    while (Xil_In32(BASE + STATUS) & 1U) {
        if (--timeout == 0) {
            xil_printf("BUSY TIMEOUT\r\n");
            return 0;
        }
    }

    Xil_Out32(BASE + X_INPUT, (uint32_t)x);
    Xil_Out32(BASE + Y_INPUT, (uint32_t)y);
    Xil_Out32(BASE + ANGLE_INPUT, (uint32_t)angle);

    Xil_Out32(BASE + CONTROL, 1U);

    timeout = TIMEOUT;

    while (!(Xil_In32(BASE + STATUS) & 2U)) {
        if (--timeout == 0) {
            xil_printf("DONE TIMEOUT\r\n");
            return 0;
        }
    }

    xo = (int32_t)Xil_In32(BASE + X_OUTPUT);
    yo = (int32_t)Xil_In32(BASE + Y_OUTPUT);
    zo = (int32_t)Xil_In32(BASE + ANGLE_OUTPUT);
    cycles = Xil_In32(BASE + CYCLE_COUNT);

    xil_printf("\r\nHardware results:\r\n");

    xil_printf("X = ");
    print_fixed(xo);
    xil_printf(" (raw: %d)\r\n", xo);

    xil_printf("Y = ");
    print_fixed(yo);
    xil_printf(" (raw: %d)\r\n", yo);

    xil_printf("Residual = %d\r\n", zo);

    xil_printf("\r\nSoftware reference:\r\n");
    xil_printf("X = %d\r\n", rx);
    xil_printf("Y = %d\r\n", ry);
    xil_printf("Residual = %d\r\n", rz);

    xil_printf("Cycles = %d\r\n", cycles);

    if (xo == rx && yo == ry &&
        zo == rz && cycles == 22) {
        xil_printf("BIT-EXACT CHECK: PASS\r\n");
        return 1;
    }

    xil_printf("BIT-EXACT CHECK: FAIL\r\n");
    return 0;
}

static int32_t degrees_to_q28(int32_t deg)
{
    return (int32_t)(((int64_t)deg * PI) / 180);
}

static void automatic_tests(void)
{
    static const int degrees[] = {
        0, 30, 45, 60, 90, -45,
        -90, 120, 180, -180
    };

    int i, passed = 0;

    for (i = 0; i < 10; i++) {
        xil_printf("\r\n====================\r\n");
        xil_printf("TEST %d: %d degrees\r\n",
                   i + 1, degrees[i]);

        passed += run_test(Q28, 0,
                   degrees_to_q28(degrees[i]));
    }

    xil_printf("\r\nGENERAL ROTATION\r\n");
    passed += run_test(Q28 / 2, Q28 / 2,
                       degrees_to_q28(45));

    xil_printf("\r\nZERO VECTOR\r\n");
    passed += run_test(0, 0, 0);

    xil_printf("\r\n====================\r\n");
    xil_printf("TOTAL PASSED: %d / 12\r\n", passed);
    xil_printf("====================\r\n");
}

static void manual_test(void)
{
    int32_t x, y, deg;

    xil_printf("\r\nEnter X (thousandths): ");
    x = read_int();

    xil_printf("Enter Y (thousandths): ");
    y = read_int();

    xil_printf("Enter angle in degrees: ");
    deg = read_int();

    if (x < -1300 || x > 1300 ||
        y < -1300 || y > 1300 ||
        deg < -180 || deg > 180 ||
        (int64_t)x*x + (int64_t)y*y >= 1900000LL) {
        xil_printf("Input outside test range.\r\n");
        return;
    }

    run_test(
        (int32_t)(((int64_t)x * Q28) / 1000),
        (int32_t)(((int64_t)y * Q28) / 1000),
        degrees_to_q28(deg)
    );
}

int main(void)
{
    int32_t option;

    init_platform();

    xil_printf("\r\n================================\r\n");
    xil_printf(" COE302 - CORDIC Accelerator\r\n");
    xil_printf(" Group T15 | Nexys A7\r\n");
    xil_printf(" Clock: 90 MHz | Q4.28\r\n");
    xil_printf("================================\r\n");

    while (1) {
        xil_printf("\r\n1. Run automatic tests\r\n");
        xil_printf("2. Enter custom rotation\r\n");
        xil_printf("3. Show system information\r\n");
        xil_printf("Select option: ");

        option = read_int();

        switch (option) {
        case 1:
            automatic_tests();
            break;

        case 2:
            manual_test();
            break;

        case 3:
            xil_printf("\r\nClock: 90 MHz\r\n");
            xil_printf("Iterations: 20\r\n");
            xil_printf("Expected cycles: 22\r\n");
            xil_printf("Core latency: 244.44 ns\r\n");
            xil_printf("AXI base: 0x44A00000\r\n");
            xil_printf("Format: Signed Q4.28\r\n");
            break;

        default:
            xil_printf("Invalid option.\r\n");
        }
    }
}
