# Componentes do firmware

- **ESP-IDF v5.4.2.** Espressif Systems (Shanghai) Co., Ltd. O projeto usa o sistema de inicialização, USB Serial/JTAG, armazenamento NVS, temporizador e drivers SPI, I2C e I2S do SDK. [Código e avisos do ESP-IDF](https://github.com/espressif/esp-idf/tree/v5.4.2) · [Apache 2.0](licencas/ESP-IDF.txt).
- **ES8311.** Driver da Espressif no repositório esp-bsp, revisão `901d9481034e2095a2faf8a72f4ecf05680ddd71`. Arquivos de código, cabeçalhos e regras de compilação preservados. [Origem](https://github.com/espressif/esp-bsp/tree/901d9481034e2095a2faf8a72f4ecf05680ddd71/components/es8311) · [Apache 2.0](components/es8311/LICENSE).
- **ILI9341.** A tabela que inicializa o painel em `main/screen.c` adapta valores do driver da Espressif. SPDX-FileCopyrightText: 2022-2026 Espressif Systems (Shanghai) CO LTD. [Driver de referência](https://github.com/espressif/esp-bsp/blob/901d9481034e2095a2faf8a72f4ecf05680ddd71/components/lcd/esp_lcd_ili9341/esp_lcd_ili9341.c) · [Apache 2.0](licencas/ESP-IDF.txt).
- **FreeRTOS Kernel V10.5.1**, adaptação do ESP-IDF. Copyright (C) 2021 Amazon.com, Inc. or its affiliates. All rights reserved. [Código e créditos](https://github.com/espressif/esp-idf/tree/v5.4.2/components/freertos/FreeRTOS-Kernel) · [MIT](licencas/FreeRTOS.md).
- **Xtensa.** Rotinas e cabeçalhos da Cadence Design Systems, Inc., com contribuições da Espressif para o ESP-IDF. [Código e créditos](https://github.com/espressif/esp-idf/tree/v5.4.2/components/xtensa) · [Aviso MIT](licencas/Xtensa-Cadence.txt).
- **TLSF.** Gerenciador de memória de Matthew Conte, adaptação da Espressif. [Código e créditos](https://github.com/espressif/tlsf/tree/2867f6883a12920b1969ff9624c0ab0e4185c2ce) · [BSD de três cláusulas](licencas/TLSF.txt).
- **Newlib.** Biblioteca padrão C da ferramenta Xtensa. [Avisos dos autores](licencas/newlib.txt).
- **GCC Runtime Library.** As rotinas de suporte do compilador GCC são distribuídas sob GPLv3 com a exceção de biblioteca de execução da GCC. [GPLv3](licencas/GCC-GPL-3.0.txt) · [GCC Runtime Library Exception 3.1](licencas/GCC-Runtime-Exception.txt).

O ESP-IDF também disponibiliza componentes de mbed TLS e micro-ecc. Os respectivos textos de distribuição acompanham a documentação. [mbed TLS](licencas/mbedtls.txt) · [micro-ecc](licencas/micro-ecc.txt).
