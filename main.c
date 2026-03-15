#include "soc.h"

// Helper to print a number to UART
void uart_print_int(uint32_t n) {
    char buf[12];
    int i = 0;
    if (n == 0) buf[i++] = '0';
    while (n > 0 && i < 11) {
        buf[i++] = (n % 10) + '0';
        n /= 10;
    }
    while (i > 0) uart_putc(buf[--i]);
}

int main() {
    // Initial configuration
    STATUS_LEDS = 0xAA;
    ECG_THRESHOLD = 0x00000800; // Adjust based on signal quality
    
    uart_print("\r\n--- ECG Real-time Waveform Streamer ---\r\n");
    uart_print("Connect a Serial Plotter to see the wave!\r\n");

    while (1) {
        uint32_t raw_reg = ECG_DATA_RAW;
        
        // Wait for a fresh sample from the XADC
        if (raw_reg & ECG_NEW_DATA_READY) {
            uint32_t sample = ECG_DATA_FILT; // Using filtered data for a smoother wave
            
            // Format: Number\n (Compatible with Arduino Serial Plotter)
            uart_print_int(sample);
            uart_print("\r\n");

            // Toggle LED to show active streaming
            static int toggle = 0;
            if (++toggle > 20) { // Toggle every 20 samples to keep it visible
                STATUS_LEDS = ~STATUS_LEDS;
                toggle = 0;
            }
        }
        
        // No delay here; we want to catch every sample provided by the XADC
    }

    return 0;
}
