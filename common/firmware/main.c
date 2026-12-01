#include <stdint.h>

#define REG_LED         (*(volatile uint32_t *)0x10000000)
#define REG_UART_DATA   (*(volatile uint32_t *)0x10000008)
#define REG_UART_STATUS (*(volatile uint32_t *)0x1000000C)

#define REG_TGT_CTRL    (*(volatile uint32_t *)0x10000100)
#define REG_TGT_PC      (*(volatile uint32_t *)0x10000104)
#define REG_TGT_IR      (*(volatile uint32_t *)0x10000108)
#define REG_TGT_STCYC   (*(volatile uint32_t *)0x1000010C)
#define REG_TGT_REG     (*(volatile uint32_t *)0x10000110)
#define REG_TGT_BP      (*(volatile uint32_t *)0x10000114)
#define REG_TGT_DIV     (*(volatile uint32_t *)0x10000120)

#define RAM_TGT_BASE    ((volatile uint32_t *)0x20000000)
#ifndef TGT_RAM_BYTES
#define TGT_RAM_BYTES   16384u
#endif
#define TGT_RAM_WORDS   (TGT_RAM_BYTES >> 2)
#define TGT_RAM_WORD_MASK (TGT_RAM_WORDS - 1u)
#define TGT_RAM_BYTE_MASK (TGT_RAM_BYTES - 1u)

static void uart_putc(char c) {
    while (REG_UART_STATUS & 1u) { }
    REG_UART_DATA = (uint8_t)c;
}

static void uart_puts(const char *s) {
    while (*s) uart_putc(*s++);
}

static char uart_getc(void) {
    while (!(REG_UART_STATUS & 2u)) { }
    return (char)(REG_UART_DATA & 0xFFu);
}

static void uart_put_hex(uint32_t val, int digits) {
    for (int i = digits - 1; i >= 0; i--) {
        uint32_t nib = (val >> (i * 4)) & 0xFu;
        uart_putc(nib < 10 ? ('0' + nib) : ('a' + nib - 10));
    }
}

static void uart_put_dec(uint32_t val) {
    char buf[12];
    int i = 0;
    if (val == 0) {
        uart_putc('0');
        return;
    }
    while (val > 0) {
        buf[i++] = '0' + (char)(val % 10u);
        val /= 10u;
    }
    while (i > 0) uart_putc(buf[--i]);
}

static int hex_val(char c) {
    if (c >= '0' && c <= '9') return c - '0';
    if (c >= 'a' && c <= 'f') return c - 'a' + 10;
    if (c >= 'A' && c <= 'F') return c - 'A' + 10;
    return -1;
}

static const char *skip_ws(const char *p) {
    while (*p == ' ' || *p == '\t') p++;
    return p;
}

static uint32_t parse_hex(const char **pp) {
    const char *p = skip_ws(*pp);
    uint32_t v = 0;
    int d;
    while ((d = hex_val(*p)) >= 0) {
        v = (v << 4) | (uint32_t)d;
        p++;
    }
    *pp = p;
    return v;
}

static void send_state(void) {
    uint32_t ctrl  = REG_TGT_CTRL;
    uint32_t pc    = REG_TGT_PC;
    uint32_t ir    = REG_TGT_IR;
    uint32_t stcyc = REG_TGT_STCYC;
    uint32_t bp    = REG_TGT_BP;

    uart_puts("{\"pc\":\"");   uart_put_hex(pc, 8);
    uart_puts("\",\"ir\":\""); uart_put_hex(ir, 8);
    uart_puts("\",\"st\":\""); uart_put_hex(stcyc & 0xFu, 1);
    uart_puts("\",\"caps\":\""); uart_put_hex((stcyc >> 28) & 0xFu, 1);
    uart_puts("\",\"cyc\":\"");  uart_put_hex((stcyc >> 4) & 0xFFFFFFu, 6);
    uart_puts("\",\"ctrl\":\""); uart_put_hex(ctrl & 0xFFu, 2);
    uart_puts("\",\"bp\":\"");   uart_put_hex(bp & 0x1FFFFu, 5);
    uart_puts("\",\"regs\":[");
    for (uint32_t i = 0; i < 32; i++) {
        REG_TGT_REG = i;
        uint32_t v = REG_TGT_REG;
        if (i > 0) uart_putc(',');
        uart_putc('"');
        uart_put_hex(v, 8);
        uart_putc('"');
    }
    uart_puts("]}\n");
}

static void reset_tgt(void) {
    REG_TGT_CTRL = 0x08u;
    for (volatile int i = 0; i < 16; i++) { }
    REG_TGT_CTRL = 0x00u;
}

int main(void) {
    static char line[512];
    reset_tgt();
    REG_LED = 0;

    while (1) {
        int len = 0;
        while (1) {
            char c = uart_getc();
            if (c == '\r' || c == '\n') {
                if (len > 0) break;
                continue;
            }
            if (len < (int)sizeof(line) - 1)
                line[len++] = c;
        }
        line[len] = '\0';

        const char *p = skip_ws(line);
        char cmd = *p++;

        switch (cmd) {
            case 'P':
                uart_puts("{\"ok\":true,\"cpu\":\"rv32i\",\"mem_bytes\":");
                uart_put_dec(TGT_RAM_BYTES);
                uart_puts("}\n");
                break;

            case 'G':
                send_state();
                break;

            case 'S': {
                uint32_t n = 1;
                p = skip_ws(p);
                if (*p) n = parse_hex(&p);
                if (n == 0) n = 1;
                for (uint32_t i = 0; i < n; i++) {
                    REG_TGT_CTRL = 0x04u;
                    uint32_t guard = 0;
                    while ((REG_TGT_CTRL & 0x02u) && guard < 100000u)
                        guard++;
                    if (REG_TGT_CTRL & 0x04u) break;
                }
                send_state();
                break;
            }

            case 'C':
                REG_TGT_CTRL = 0x02u;
                send_state();
                break;

            case 'R':
                p = skip_ws(p);
                if (*p) REG_TGT_DIV = parse_hex(&p);
                REG_TGT_CTRL = 0x01u;
                uart_puts("{\"ok\":true}\n");
                break;

            case 'H':
                REG_TGT_CTRL = 0x00u;
                send_state();
                break;

            case 'Z':
                reset_tgt();
                send_state();
                break;

            case 'B':
                p = skip_ws(p);
                if (*p == '-') {
                    REG_TGT_BP = 0u;
                } else {
                    REG_TGT_BP = 0x10000u | (parse_hex(&p) & 0xFFFFu);
                }
                uart_puts("{\"ok\":true}\n");
                break;

            case 'L': {
                uint32_t addr = (parse_hex(&p) & (TGT_RAM_BYTE_MASK & ~3u)) >> 2; // word index
                p = skip_ws(p);
                uint32_t wcount = 0;
                while (hex_val(p[0]) >= 0 && hex_val(p[1]) >= 0 &&
                       hex_val(p[2]) >= 0 && hex_val(p[3]) >= 0 &&
                       hex_val(p[4]) >= 0 && hex_val(p[5]) >= 0 &&
                       hex_val(p[6]) >= 0 && hex_val(p[7]) >= 0) {
                    uint32_t w = 0;
                    for (int b = 0; b < 4; b++) {
                        uint32_t byte_v = (uint32_t)((hex_val(p[b*2]) << 4) | hex_val(p[b*2+1]));
                        w |= (byte_v << (b * 8)); // little-endian bytes -> 32-bit word
                    }
                    RAM_TGT_BASE[(addr + wcount) & TGT_RAM_WORD_MASK] = w;
                    wcount++;
                    p += 8;
                }
                uart_puts("{\"ok\":true,\"words\":\"");
                uart_put_hex(wcount, 4);
                uart_puts("\"}\n");
                break;
            }

            case 'M': {
                uint32_t addr = (parse_hex(&p) & (TGT_RAM_BYTE_MASK & ~3u)) >> 2;
                uint32_t wcnt = parse_hex(&p);
                if (wcnt == 0 || wcnt > 64) wcnt = 16;
                uart_puts("{\"addr\":\"");
                uart_put_hex(addr << 2, 4);
                uart_puts("\",\"words\":[");
                for (uint32_t i = 0; i < wcnt; i++) {
                    if (i > 0) uart_putc(',');
                    uart_putc('"');
                    uart_put_hex(RAM_TGT_BASE[(addr + i) & TGT_RAM_WORD_MASK], 8);
                    uart_putc('"');
                }
                uart_puts("]}\n");
                break;
            }

            default:
                uart_puts("{\"ok\":false,\"err\":\"unknown_cmd\"}\n");
                break;
        }
    }
    return 0;
}
