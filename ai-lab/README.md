# PHOTO AI CORE — laboratorio de modelos

Este directorio es independiente de la aplicación iOS. Aquí construiremos y versionaremos el código de investigación y entrenamiento de nuestros modelos.

## Primera fase

1. Verificar el entorno GPU con `00_environment_check.ipynb`.
2. Definir el primer objetivo de aprendizaje y la arquitectura base.
3. Probar el pipeline con imágenes de prueba no personales.
4. Revisar privacidad y condiciones del proveedor antes de transferir fotografías personales.
5. Guardar checkpoints y pesos exportables fuera de sesiones efímeras.

## Reglas

- No subir secretos, contraseñas, tokens ni claves al repositorio.
- No subir fotografías personales ni datos biométricos al repositorio.
- No activar servicios de pago ni facturación automática.
- Cada experimento debe registrar modelo base, dataset, configuración, métricas y resultado.
- El código y los pesos deben poder migrarse a otro proveedor.

## Entorno inicial

Kaggle Notebooks es la primera opción a evaluar por su GPU gratuita y la posibilidad de versionar notebooks. La disponibilidad de GPU y las cuotas pueden variar. El cuaderno de comprobación no procesa ni carga fotografías personales.