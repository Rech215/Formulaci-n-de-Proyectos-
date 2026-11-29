import 'package:flutter/material.dart';

import '../../core/errors/domain_exception.dart';
import 'error_info.dart';

/// Presenta mensajes de error amigables sin cerrar la pantalla actual.
abstract final class ErrorFeedback {
  static void show(
    BuildContext context,
    DomainException? error, {
    bool esPremium = false,
  }) {
    if (error == null) return;
    final info = infoDeError(error, esPremium: esPremium);

    final messenger = ScaffoldMessenger.of(context);
    messenger.hideCurrentSnackBar();
    messenger.showSnackBar(
      SnackBar(
        behavior: SnackBarBehavior.floating,
        backgroundColor: info.color,
        content: Row(
          children: <Widget>[
            Icon(info.icono, color: Colors.white, size: 20),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                '${info.titulo}: ${info.mensaje}',
                style: const TextStyle(color: Colors.white),
              ),
            ),
          ],
        ),
        action: SnackBarAction(
          label: 'Cerrar',
          textColor: Colors.white,
          onPressed: messenger.hideCurrentSnackBar,
        ),
      ),
    );
  }

  static Future<void> showAlert(BuildContext context, DomainException? error) {
    if (error == null) return Future<void>.value();
    final info = infoDeError(error);

    return showDialog<void>(
      context: context,
      builder: (dialogContext) => AlertDialog(
        icon: Icon(info.icono, color: info.color, size: 36),
        title: Text(info.titulo),
        content: Text(info.mensaje),
        actions: <Widget>[
          TextButton(
            onPressed: () => Navigator.of(dialogContext).pop(),
            child: const Text('Entendido'),
          ),
        ],
      ),
    );
  }
}
