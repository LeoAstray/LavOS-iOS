# LavOS para iPhone

LavOS convierte una pantalla externa en un escritorio de ventanas. El iPhone hace de trackpad y teclado. Incluye navegador, ChatGPT web, reloj, contador y cronómetro. Requiere iOS 26 o posterior. Sin pantalla externa, la vista previa permite probar el escritorio.

## Primeros pasos

1. Conecta un monitor privado y espera a que el mando indique **Conectado**.
2. Pulsa el globo o elige **ChatGPT → Abrir ChatGPT en ventana**. Pulsa **Mostrar** cuando quieras compartir la página.
3. Mueve el cursor con un dedo, toca para hacer clic y desliza dos dedos para desplazar la ventana web activa. Las flechas ofrecen una alternativa.
4. Haz clic en un campo y escribe en el iPhone. El sitio recibe los cambios al escribir. En el cuadro de ChatGPT, **Enviar** activa el botón del sitio cuando se ha sincronizado el texto. **Listo** cierra el teclado sin enviar. Si cambia la página o difieren los borradores, revisa el monitor y usa el botón del sitio.
5. Pulsa la cuadrícula para repartir las ventanas o las flechas diagonales para ampliar. En la 0.8, pulsa **⋯** para elegir un zoom independiente por ventana entre el 80 % y el 150 %, avanzar, recargar o pasar al modo privado en el iPhone. El zoom privado vuelve al 100 %.

6. En la 0.9, toca las flechas a la izquierda de Clic para volver a la ventana anterior o los rectángulos de la derecha para elegir una ventana abierta. La pantalla completa se conserva y las páginas ocultas siguen ocultas.

7. En la 0.10, abre los rectángulos junto a Clic para dividir las dos últimas ventanas en mitades, ampliar la activa, intercambiar lados o deshacer.

8. En la 0.11, abre ⋯ y elige Buscar en la página. Escribe una palabra y pulsa Siguiente o Anterior para recorrer el contenido cargado. El resultado se muestra en el monitor.

## Privacidad y límites

Usa el modo del teléfono para datos sensibles y evita proyectar conversaciones privadas. Al cambiar de aplicación, iOS puede duplicar la pantalla. Las ventanas web usan almacenes independientes en memoria. Las búsquedas se envían a DuckDuckGo. Algunos sitios requieren gestos nativos o restringen el acceso integrado. La app nativa de ChatGPT se abre en el teléfono mediante un atajo opcional. LavOS es independiente de Apple y OpenAI.

## Compilación y pruebas

Con Xcode 26 seleccionado y Python 3, ejecuta desde la raíz en macOS.

```sh
python3 scripts/check.py
python3 -m unittest discover -s Tests -p 'test_*.py'
bash scripts/build.sh
python3 scripts/verify_ipa.py
```

El resultado es `build/LavOS.ipa` para iPhone arm64 con firma ad hoc de comprobación. Requiere refirma antes de instalar. No incluye una identidad personal. Para la prueba local de edición, ejecuta `bash scripts/simulator.sh` en un simulador iOS 26 recién preparado y comprueba que aparece `POINTER_OK`.

La versión 0.9 comprueba los cambios de ventana, además de el zoom y el envío único en un formulario local y prueba el borrado de un emoji sin perder el espacio precedente. Escribe «Hola 👋», borra solo el emoji y añade «mundo». Comprueba que queda «Hola mundo». Repite con un monitor y verifica que al levantar un dedo después de desplazarte no se produzca un clic.

[Versiones de prueba](https://github.com/LeoAstray/LavOS-iOS/releases) · [Seguridad](SECURITY.md) · [Condiciones de uso](LICENSE)
