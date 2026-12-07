#include "screen.h"
#include <stdint.h>
#include <string.h>
#include "driver/spi_master.h"
#include "driver/gpio.h"
#include "freertos/FreeRTOS.h"
#include "freertos/task.h"
#include "esp_attr.h"

enum { WIDTH=320, HEIGHT=240, STRIP=4 };
static spi_device_handle_t panel;
DMA_ATTR static uint16_t pixels[WIDTH * STRIP];
static const uint8_t font[26][7] = {
    {14,17,17,31,17,17,17},{30,17,17,30,17,17,30},{14,17,16,16,16,17,14},
    {30,17,17,17,17,17,30},{31,16,16,30,16,16,31},{31,16,16,30,16,16,16},
    {14,17,16,23,17,17,15},{17,17,17,31,17,17,17},{31,4,4,4,4,4,31},
    {7,2,2,2,18,18,12},{17,18,20,24,20,18,17},{16,16,16,16,16,16,31},
    {17,27,21,21,17,17,17},{17,25,25,21,19,19,17},{14,17,17,17,17,17,14},
    {30,17,17,30,16,16,16},{14,17,17,17,21,18,13},{30,17,17,30,20,18,17},
    {15,16,16,14,1,1,30},{31,4,4,4,4,4,4},{17,17,17,17,17,17,14},
    {17,17,17,17,17,10,4},{17,17,17,21,21,21,10},{17,17,10,4,10,17,17},
    {17,17,10,4,4,4,4},{31,1,2,4,8,16,31}
};
static esp_err_t transfer(int data, const void *bytes, size_t size) {
    gpio_set_level(46, data);
    spi_transaction_t t = { .length=size*8, .tx_buffer=bytes };
    return spi_device_polling_transmit(panel, &t);
}
static esp_err_t command(uint8_t cmd, const uint8_t *params, size_t n) {
    esp_err_t err=transfer(0,&cmd,1);
    return err == ESP_OK && n ? transfer(1,params,n) : err;
}
static bool glyph_pixel(const char *s, int x, int y, int scale, int left, int top) {
    if (x < left || y < top || y >= top+7*scale) return false;
    int col = (x-left)/scale, pos = col/6;
    if (pos >= (int)strlen(s) || col%6 >= 5) return false;
    char c=s[pos];
    if (c < 'A' || c > 'Z') return false;
    return (font[c-'A'][(y-top)/scale] & (16 >> (col%6))) != 0;
}
bool screen_start(void) {
    gpio_set_direction(45,GPIO_MODE_OUTPUT);
    gpio_set_level(45,0);
    gpio_set_direction(46,GPIO_MODE_OUTPUT);
    spi_bus_config_t bus={.mosi_io_num=11,.miso_io_num=-1,.sclk_io_num=12,
        .quadwp_io_num=-1,.quadhd_io_num=-1,.max_transfer_sz=sizeof(pixels)};
    spi_device_interface_config_t cfg={.clock_speed_hz=20000000,.mode=0,.spics_io_num=10,.queue_size=1};
    if(spi_bus_initialize(SPI2_HOST,&bus,SPI_DMA_CH_AUTO)!=ESP_OK ||
       spi_bus_add_device(SPI2_HOST,&cfg,&panel)!=ESP_OK) return false;
    command(0x01,NULL,0); vTaskDelay(pdMS_TO_TICKS(150)); // Software reset.
    command(0x11,NULL,0); vTaskDelay(pdMS_TO_TICKS(140)); // Sleep out.
    /* ILI9341 power/frame setup from Espressif's Apache-2.0 esp_lcd_ili9341. */
    static const struct { uint8_t reg, count, bytes[5]; } init[]={
        {0xCF,3,{0x00,0xAA,0xE0}}, {0xED,4,{0x67,0x03,0x12,0x81}},
        {0xE8,3,{0x8A,0x01,0x78}}, {0xCB,5,{0x39,0x2C,0x00,0x34,0x02}},
        {0xF7,1,{0x20}}, {0xEA,2,{0,0}}, {0xC0,1,{0x23}}, {0xC1,1,{0x11}},
        {0xC5,2,{0x43,0x4C}}, {0xC7,1,{0xA0}}, {0xB1,2,{0x00,0x1B}},
        {0xF2,1,{0x00}}, {0x26,1,{0x01}}, {0xB7,1,{0x07}},
        {0xB6,3,{0x08,0x82,0x27}}
    };
    for(size_t i=0;i<sizeof(init)/sizeof(init[0]);i++)
        command(init[i].reg,init[i].bytes,init[i].count);
    uint8_t fmt=0x55, landscape=0x28;
    command(0x3A,&fmt,1); command(0x36,&landscape,1);
    command(0x21,NULL,0); command(0x29,NULL,0);
    gpio_set_level(45,1);
    return true;
}
void screen_show(const char *state,const char *prompt,int marks) {
    if(!panel) return;
    const uint16_t blue=0x2d9f, white=0xffff, pale=0xadd7, bg=0x0863;
    uint8_t columns[]={0,0,(WIDTH-1)>>8,(WIDTH-1)&255};
    uint8_t rows[]={0,0,(HEIGHT-1)>>8,(HEIGHT-1)&255};
    command(0x2A,columns,4); command(0x2B,rows,4); command(0x2C,NULL,0);
    int title_size=strlen(state)>12?3:4;
    for(int top=0;top<HEIGHT;top+=STRIP) {
        for(int i=0;i<STRIP*WIDTH;i++){
            int x=i%WIDTH, y=top+i/WIDTH;
            uint16_t color=bg;
            if(glyph_pixel("PALMAS",x,y,2,18,22)) color=blue;
            else if(glyph_pixel(state,x,y,title_size,18,84)) color=white;
            else if(glyph_pixel(prompt,x,y,2,18,145)) color=pale;
            else if(y>=199 && y<212 && x>=18 && x<18+3*64) {
                int k=(x-18)/64;
                if((x-18)%64<50) color=k<marks?blue:0x4a69;
            }
            pixels[i]=__builtin_bswap16(color);
        }
        transfer(1,pixels,sizeof(pixels));
    }
}
