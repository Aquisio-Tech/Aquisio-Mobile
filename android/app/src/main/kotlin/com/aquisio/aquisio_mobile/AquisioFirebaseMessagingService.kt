package com.aquisio.aquisio_mobile

import com.google.firebase.messaging.FirebaseMessagingService
import com.google.firebase.messaging.RemoteMessage

// Serviço nativo responsável por receber mensagens push e atualizações de token do Firebase.
class AquisioFirebaseMessagingService : FirebaseMessagingService() {
    override fun onNewToken(token: String) {
        super.onNewToken(token)
        MainActivity.notificarNovoTokenFcm(applicationContext, token)
    }

    override fun onMessageReceived(remoteMessage: RemoteMessage) {
        super.onMessageReceived(remoteMessage)

        // Extrai o payload e normaliza o tópico de origem (com fallback para o tópico padrão).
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

        // Prioriza o bloco notification do FCM e aceita chaves alternativas em PT/EN no campo data.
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

        // Extrai metadados de roteamento (categoria, entidade alvo e destinatário).
        val categoria = dados["categoria"]
            ?: if (ehManutencao) "manutencao" else "sistema"
        val referenciaTipo = dados["referencia_tipo"] ?: dados["referenciaTipo"]
        val referenciaId = (dados["referencia_id"] ?: dados["referenciaId"])?.toIntOrNull()
        val destinatarioId = (dados["destinatario_id"] ?: dados["usuario_id"] ?: dados["destinatarioId"])?.toIntOrNull()

        // Exibe a notificação na barra de status do sistema.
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

        // Encaminha também para o Flutter em primeiro plano atualizar a central de notificações.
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
