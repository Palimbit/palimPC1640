# palimPC1640 0.1.0

Esta es la primera versión de palimPC1640, y es experimental. Recrea el Amstrad PC1640 de 1987 en placas SiDi y MiSTer.

## Qué incluye

- 8086 a 8 MHz, con 640 KiB de RAM.
- La tarjeta gráfica interna, con los modos EGA y los compatibles con CGA, MDA, Hercules y Plantronics, en los monitores ECD, CD y MD80.
- Disquetera A: de 360 KiB y una B: opcional de 720 o 360 KiB.
- Disco duro opcional de 10 o 20 MB.
- Teclado, ratón, reloj y altavoz. La configuración y el reloj se guardan en un fichero.
- AdLib, 2 MB de EMS y sonidos de las unidades, opcionales.
- Solo en MiSTer: 8087, Sound Blaster 2.0 y MPU-401 en modo UART, opcionales.

## Qué hace falta

El core no lleva ROM. La BIOS y la ROM de la tarjeta gráfica las tienes que aportar tú. Para usar un disco duro necesitas además la ROM de su controladora, y para la Sound Blaster, la imagen de su DSP. En [SETUP.md](SETUP.md), en inglés, están los nombres, los tamaños y dónde va cada fichero. El paquete trae imágenes de disco duro en blanco y un fichero de configuración en blanco.

## Límites conocidos

### Discos

No cambies el disquete mientras una copia está en marcha. DOS puede no darse cuenta y seguir escribiendo en el nuevo, como previsiblemente pasaría en un PC1640 real. En una prueba con una versión anterior ocurrió en 2 cambios de 15. Cuando el PC haya terminado puedes cambiarlo; espera después unos 5 segundos, porque la unidad queda vacía 4. Si DOS da un error a mitad de una copia, vuelve a poner el disco anterior, espera otra vez y contesta Reintentar. Si contestas Abandonar con el disco nuevo en la unidad, DOS puede estropear el directorio de ese disco.

Cambiar o quitar la imagen de C: reinicia el PC. Si la tarjeta SD se queda parada más de unos dos segundos, DOS puede mostrar un error de disco. Elige Reintentar: el core sigue funcionando y no hace falta volver a cargarlo. En la SiDi esto solo se ha simulado.

Con `Disk timing` en `Fast` se oye el motor de la disquetera, pero no los pasos del cabezal.

### La imagen en MiSTer

HDMI muestra de fábrica la imagen original del core. Un monitor de 15 kHz no tiene imagen hasta que pongas `Analog output` en `TV 15 kHz` en el menú, con HDMI conectado; HDMI muestra entonces también la imagen de TV. Lo explica [SETUP.md](SETUP.md), en inglés.

### Lo demás

Ctrl+Alt+Supr solo funciona con el Supr del teclado numérico, porque el teclado Amstrad tiene otra tecla de borrar. No hay lápiz óptico: los programas ven una máquina sin él.

El core no es exacto ciclo a ciclo, y el 8087 no está completo. Algunos detalles pequeños siguen lo que esperan los programas, porque no se ha encontrado un documento que los describa. Las dos placas pasan las comprobaciones de tiempos de su compilación, que no es lo mismo que una prueba en la placa: el [README](../README.md), en inglés, cuenta qué se ha probado.

## Bitstreams

Compilaciones del 30 de diciembre de 2026. SHA-256:

- SiDi: `dc54adba56bc6435a1d0dedd8a69f14599b0b8bcc9c941f433c2abdad2b1b8cc`
- MiSTer: `30bcc93580a7e465635c8a78ac182cbdc1691c344970f56c0dcb8a995e848d00`

Licencia: GPL-3.0-or-later; las partes de otros autores conservan la suya, que figura en [NOTICE.md](../NOTICE.md). No tiene relación con Amstrad.
