idf_component_register(SRCS "main.c" "recognition.c" "screen.c"
    INCLUDE_DIRS "." PRIV_REQUIRES driver es8311 nvs_flash esp_hw_support esp_timer)
