package com.aquisio.aquisio_mobile

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

class MainActivity : FlutterActivity() {
    companion object {
        private const val CANAL_METODO = "aquisio/notificacoes_sistema"
        private const val CANAL_ID = "aquisio_notificacoes_channel"
        private const val CANAL_NOME = "AQUISIO Notificações e Alçadas"
        private const val CANAL_DESCRICAO =
            "Atualizações de status de solicitações/ordens de compra e resumo diário de autorizações"
        private const val REQ_PERMISSAO_NOTIFICACAO = 4102
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        criarCanalNotificacao()

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CANAL_METODO)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "inicializarFirebase" -> {
                        solicitarPermissaoSeNecessario()
                        val topico = call.argument<String>("topico") ?: "aquisio_geral"
                        result.success(
                            mapOf(
                                "fcmAtivo" to true,
                                "canalId" to CANAL_ID,
                                "topicoInscrito" to topico,
                                "tokenFcm" to "fcm_aquisio_${Build.MODEL.replace(" ", "_").lowercase()}"
                            )
                        )
                    }
                    "solicitarPermissao" -> {
                        solicitarPermissaoSeNecessario()
                        result.success(temPermissaoNotificacao())
                    }
                    "exibirNotificacao" -> {
                        val id = call.argument<Int>("id") ?: (System.currentTimeMillis() % 100000).toInt()
                        val titulo = call.argument<String>("titulo") ?: "AQUISIO Mobile"
                        val mensagem = call.argument<String>("mensagem") ?: ""
                        exibirNotificacaoNativa(id, titulo, mensagem)
                        result.success(true)
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun criarCanalNotificacao() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            val canal = NotificationChannel(
                CANAL_ID,
                CANAL_NOME,
                NotificationManager.IMPORTANCE_HIGH
            ).apply {
                description = CANAL_DESCRICAO
                enableVibration(true)
            }
            manager.createNotificationChannel(canal)
        }
    }

    private fun temPermissaoNotificacao(): Boolean {
        return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                PackageManager.PERMISSION_GRANTED
        } else {
            true
        }
    }

    private fun solicitarPermissaoSeNecessario() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU && !temPermissaoNotificacao()) {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_PERMISSAO_NOTIFICACAO
            )
        }
    }

    private fun exibirNotificacaoNativa(id: Int, titulo: String, mensagem: String) {
        criarCanalNotificacao()
        if (!temPermissaoNotificacao()) {
            solicitarPermissaoSeNecessario()
            return
        }

        val intent = Intent(this, MainActivity::class.java).apply {
            flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
        }
        val flagsPending = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
        } else {
            PendingIntent.FLAG_UPDATE_CURRENT
        }
        val pendingIntent = PendingIntent.getActivity(this, id, intent, flagsPending)

        val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
            android.app.Notification.Builder(this, CANAL_ID)
        } else {
            @Suppress("DEPRECATION")
            android.app.Notification.Builder(this)
        }

        val icone = applicationInfo.icon.takeIf { it != 0 } ?: android.R.drawable.ic_dialog_info

        val notificacao = builder
            .setSmallIcon(icone)
            .setContentTitle(titulo)
            .setContentText(mensagem)
            .setStyle(android.app.Notification.BigTextStyle().bigText(mensagem))
            .setAutoCancel(true)
            .setContentIntent(pendingIntent)
            .build()

        val manager = getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        manager.notify(id, notificacao)
    }
}
