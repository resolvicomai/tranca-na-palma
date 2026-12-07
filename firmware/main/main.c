#include <ctype.h>
#include <math.h>
#include <stdio.h>
#include <string.h>
#include "driver/gpio.h"
#include "driver/i2c.h"
#include "driver/i2s_std.h"
#include "driver/usb_serial_jtag.h"
#include "esp_check.h"
#include "esp_mac.h"
#include "esp_timer.h"
#include "es8311.h"
#include "freertos/FreeRTOS.h"
#include "freertos/queue.h"
#include "freertos/task.h"
#include "nvs.h"
#include "nvs_flash.h"
#include "recognition.h"
#include "screen.h"

typedef struct { const char *title, *prompt; int marks; } screen_message_t;
static QueueHandle_t screen_queue;
static i2s_chan_handle_t mic;
static nvs_handle_t storage;
static bool storage_ok, mic_ok, learning, trained;
typedef struct { rhythm_t rhythm; uint16_t minimum_peak, version; } learned_rhythm_t;
static learned_rhythm_t saved;
static uint16_t teaching_peaks[3];
static uint32_t hits[3], lesson_start_ms, normal_resume_ms, banner_until_ms, last_hit_ms;
static unsigned hit_count;
static char serial_id[13];
static const char *TAG = "palmas";

static uint32_t now_ms(void) { return (uint32_t)(esp_timer_get_time()/1000); }
static void say(const char *event) {
    char line[95];
    int n=snprintf(line,sizeof(line),"PALMAS/1 %s\n",event);
    if(n>0 && n<(int)sizeof(line)) usb_serial_jtag_write_bytes(line,n,0);
}
static void show(const char *title,const char *prompt,int marks) {
    screen_message_t m={title,prompt,marks};
    if(screen_queue) xQueueOverwrite(screen_queue,&m);
}
static void screen_task(void *unused) {
    screen_message_t m;
    if(!screen_start()) { vTaskDelete(NULL); return; }
    for(;;) if(xQueueReceive(screen_queue,&m,portMAX_DELAY))
        screen_show(m.title,m.prompt,m.marks);
}
static void idle_screen(void) {
    if(!mic_ok) show("ERRO NO MIC","VEJA O MAC",0);
    else if(!storage_ok) show("ERRO AO SALVAR","VEJA O MAC",0);
    else if(learning) show("ENSINANDO","BATA TRES PALMAS",hit_count);
    else if(trained) show("OUVINDO","REPITA SEU RITMO",hit_count);
    else show("SEM RITMO","ENSINE PELO MAC",0);
}
static void ready(void) {
    char msg[52];
    snprintf(msg,sizeof(msg),"READY %s %s",serial_id,trained?"TRAINED":"UNTRAINED");
    say(msg);
    if(!mic_ok) say("ERROR MICROPHONE");
    if(!storage_ok) say("ERROR STORAGE");
}
static void stop_lesson(void) {
    learning=false;
    hit_count=0;
    banner_until_ms=0;
    idle_screen();
}
static void read_command(const char *line) {
    if(!strcmp(line,"PALMAS/1 HELLO") || !strcmp(line,"PALMAS/1 STATUS")) ready();
    else if(!strcmp(line,"PALMAS/1 LEARN")) {
        if(!mic_ok) {say("ERROR MICROPHONE");return;}
        if(!storage_ok) {say("ERROR STORAGE");return;}
        learning=true; hit_count=0; banner_until_ms=0; normal_resume_ms=0;
        lesson_start_ms=now_ms();
        say("LEARNING");
        idle_screen();
    } else if(!strcmp(line,"PALMAS/1 CANCEL")) { stop_lesson(); ready(); }
}
static void poll_usb(void) {
    static char cmd[80];
    static unsigned len;
    static bool discard;
    uint8_t bytes[128];
    int count=usb_serial_jtag_read_bytes(bytes,sizeof(bytes),0);
    for(int i=0;i<count;i++) {
        if(bytes[i]=='\r') continue;
        if(bytes[i]=='\n') {
            cmd[len]='\0';
            if(!discard && len) read_command(cmd);
            len=0; discard=false;
        } else if(len<sizeof(cmd)-1 && bytes[i]>=32 && bytes[i]<=126) cmd[len++]=(char)bytes[i];
        else discard=true;
    }
}
static esp_err_t start_microphone(void) {
    /* On this board the amplifier is active low. Leave it off. */
    gpio_set_direction(1,GPIO_MODE_OUTPUT);
    gpio_set_level(1,1);
    i2c_config_t bus={.mode=I2C_MODE_MASTER,.sda_io_num=16,.scl_io_num=15,
        .sda_pullup_en=GPIO_PULLUP_ENABLE,.scl_pullup_en=GPIO_PULLUP_ENABLE,.master.clk_speed=100000};
    ESP_RETURN_ON_ERROR(i2c_param_config(I2C_NUM_0,&bus),TAG,"i2c");
    ESP_RETURN_ON_ERROR(i2c_driver_install(I2C_NUM_0,I2C_MODE_MASTER,0,0,0),TAG,"i2c driver");
    i2s_chan_config_t chans=I2S_CHANNEL_DEFAULT_CONFIG(I2S_NUM_0,I2S_ROLE_MASTER);
    chans.dma_frame_num=AUDIO_BLOCK; chans.dma_desc_num=12;
    ESP_RETURN_ON_ERROR(i2s_new_channel(&chans,NULL,&mic),TAG,"i2s");
    i2s_std_config_t cfg={
        .clk_cfg=I2S_STD_CLK_DEFAULT_CONFIG(16000),
        .slot_cfg=I2S_STD_PHILIPS_SLOT_DEFAULT_CONFIG(I2S_DATA_BIT_WIDTH_16BIT,I2S_SLOT_MODE_MONO),
        .gpio_cfg={.mclk=4,.bclk=5,.ws=7,.dout=I2S_GPIO_UNUSED,.din=6},
    };
    cfg.slot_cfg.slot_mask=I2S_STD_SLOT_LEFT;
    ESP_RETURN_ON_ERROR(i2s_channel_init_std_mode(mic,&cfg),TAG,"i2s pins");
    ESP_RETURN_ON_ERROR(i2s_channel_enable(mic),TAG,"i2s clock");
    es8311_handle_t dev=es8311_create(I2C_NUM_0,ES8311_ADDRESS_0);
    if(!dev) return ESP_ERR_NO_MEM;
    es8311_clock_config_t clk={.mclk_from_mclk_pin=true,.mclk_frequency=4096000,.sample_frequency=16000};
    ESP_RETURN_ON_ERROR(es8311_init(dev,&clk,ES8311_RESOLUTION_16,ES8311_RESOLUTION_16),TAG,"es8311");
    ESP_RETURN_ON_ERROR(es8311_microphone_config(dev,false),TAG,"analog microphone");
    return es8311_microphone_gain_set(dev,ES8311_MIC_GAIN_36DB);
}
static void load_pattern(void) {
    /* Never erase unrelated NVS in order to repair our own settings. */
    storage_ok=nvs_flash_init()==ESP_OK && nvs_open("palmas",NVS_READWRITE,&storage)==ESP_OK;
    size_t bytes=sizeof(saved);
    if(storage_ok && nvs_get_blob(storage,"rhythm_v1",&saved,&bytes)==ESP_OK)
        trained=bytes==sizeof(saved) && saved.version==1 && plausible_rhythm(saved.rhythm);
}
static void handle_hit(uint32_t timestamp, float peak) {
    if(normal_resume_ms && (int32_t)(normal_resume_ms-now_ms())>0) return;
    normal_resume_ms=0;
    if(trained && !learning && peak < saved.minimum_peak * 0.32f) return;
    if(hit_count && timestamp-hits[hit_count-1]>MAX_GAP_MS) {
        if(learning) {say("ERROR RHYTHM_RANGE");stop_lesson();return;}
        hit_count=0;
    }
    say("CLAP");
    if(!learning && !trained) return;
    last_hit_ms=now_ms();
    if(learning) teaching_peaks[hit_count]=(uint16_t)fminf(peak,65535);
    hits[hit_count++]=timestamp;
    if(hit_count<3) { idle_screen(); return; }
    rhythm_t offered={hits[1]-hits[0],hits[2]-hits[1]};
    if(learning) {
        if(!plausible_rhythm(offered)) {say("ERROR RHYTHM_RANGE");stop_lesson();return;}
        uint16_t lowest=teaching_peaks[0];
        for(unsigned i=1;i<3;i++) if(teaching_peaks[i]<lowest) lowest=teaching_peaks[i];
        learned_rhythm_t candidate={.rhythm=offered,.minimum_peak=lowest,.version=1};
        if(nvs_set_blob(storage,"rhythm_v1",&candidate,sizeof(candidate))!=ESP_OK || nvs_commit(storage)!=ESP_OK) {
            say("ERROR STORAGE");stop_lesson();return;
        }
        saved=candidate; trained=true; learning=false;
        say("LEARNED");
        show("RITMO SALVO","REPITA PARA TESTAR",3);
    } else if(same_rhythm(saved.rhythm,offered)) {
        say("MATCH");show("ACERTOU","RITMO RECONHECIDO",3);
    } else {
        hit_count=0;
        say("MISS");
        show("TENTE DE NOVO","RITMO DIFERENTE",0);
        banner_until_ms=now_ms()+400;
        return;
    }
    hit_count=0;
    /* Prevent the learning round and its echoes from causing a lock. */
    normal_resume_ms=now_ms()+1150;
    banner_until_ms=normal_resume_ms;
}
void app_main(void) {
    usb_serial_jtag_driver_config_t usb={.tx_buffer_size=1024,.rx_buffer_size=512};
    ESP_ERROR_CHECK(usb_serial_jtag_driver_install(&usb));
    uint8_t id[6]={0};
    ESP_ERROR_CHECK(esp_efuse_mac_get_default(id));
    snprintf(serial_id,sizeof(serial_id),"%02X%02X%02X%02X%02X%02X",id[0],id[1],id[2],id[3],id[4],id[5]);
    screen_queue=xQueueCreate(1,sizeof(screen_message_t));
    if(screen_queue) xTaskCreatePinnedToCore(screen_task,"display",4096,NULL,3,NULL,1);
    load_pattern();
    mic_ok=start_microphone()==ESP_OK;
    ready();idle_screen();

    clap_detector_t detector={0};
    int16_t samples[AUDIO_BLOCK];
    size_t filled=0;
    uint32_t audio_ms=now_ms();
    int read_failures=0;
    for(;;) {
        poll_usb();
        uint32_t now=now_ms();
        if(learning && now-lesson_start_ms>20000) {say("ERROR LEARN_TIMEOUT");stop_lesson();}
        if(!learning && hit_count && now-last_hit_ms>MAX_GAP_MS) {hit_count=0;idle_screen();}
        if(banner_until_ms && (int32_t)(now-banner_until_ms)>=0) {banner_until_ms=0;idle_screen();}
        if(!mic_ok) { vTaskDelay(pdMS_TO_TICKS(8));continue; }
        size_t received=0;
        esp_err_t err=i2s_channel_read(mic,((uint8_t*)samples)+filled,sizeof(samples)-filled,&received,50);
        if(err!=ESP_OK && !received) {
            if(++read_failures==8) {mic_ok=false;say("ERROR MICROPHONE");stop_lesson();}
            continue;
        }
        read_failures=0; filled+=received;
        if(filled==sizeof(samples)) {
            uint32_t onset=0;
            if(detect_clap(&detector,samples,audio_ms,&onset)) handle_hit(onset,detector.burst_peak);
            audio_ms+=8; filled=0;
        }
    }
}
