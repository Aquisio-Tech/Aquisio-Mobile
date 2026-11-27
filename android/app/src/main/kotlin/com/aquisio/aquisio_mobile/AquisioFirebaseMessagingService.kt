package com.aquisio.aquisio_mobile

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

class AquisioFirebaseMessagingService : FirebaseMessagingService() {

    override fun onNewToken(token: String) {
        super.onNewToken(token)
        MainActivity.notificarNovoTokenFcm(applicationContext, token)
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)

        val dados = remoteMessage.data
        val origem = remoteMessage.from ?: MainActivity.TOPICO_PADRAO_MANUTENCAO
        val topico = origem.removePrefix("/topics/")

        val ehManutencao = topico == MainActivity.TOPICO_PADRAO_MANUTENCAO ||
            dados["categoria"]?.lowercase() == "manutencao" ||
            dados["tipo"]?.lowercase() == "manutencao"

        val tituloPadrao = if (ehManutencao) {
            "Manutenção Programada — AQUISIO"
        } else {
            "AQUISIO Mobile"
        }

        val titulo = remoteMessage.notification?.title
            ?: dados["titulo"]
            ?: dados["title"]
            ?: dados["assunto"]
            ?: tituloPadrao

        val mensagem = remoteMessage.notification?.body
            ?: dados["mensagem"]
            ?: dados["body"]
            ?: ""

        val idNotif = dados["id"]?.toIntOrNull()
            ?: ((System.currentTimeMillis() % 90000).toInt() + 50000)

        val categoria = dados["categoria"]
            ?: if (ehManutencao) "manutencao" else "sistema"
        val referenciaTipo = dados["referencia_tipo"] ?: dados["referenciaTipo"]
        val referenciaId = (dados["referencia_id"] ?: dados["referenciaId"])?.toIntOrNull()
        val destinatarioId = (dados["destinatario_id"] ?: dados["usuario_id"] ?: dados["destinatarioId"])?.toIntOrNull()

        MainActivity.exibirNotificacaoDoContexto(
            context = applicationContext,
            id = idNotif,
            titulo = titulo,
            mensagem = mensagem,
            tipo = if (ehManutencao) "manutencao" else "status",
            categoria = categoria,
            topico = topico,
            referenciaTipo = referenciaTipo,
            referenciaId = referenciaId
        )

        MainActivity.encaminharMensagemFcmParaFlutter(
            id = idNotif,
            titulo = titulo,
            mensagem = mensagem,
            categoria = categoria,
            topico = topico,
            referenciaTipo = referenciaTipo,
            referenciaId = referenciaId,
            destinatarioId = destinatarioId
        )
    }
}
