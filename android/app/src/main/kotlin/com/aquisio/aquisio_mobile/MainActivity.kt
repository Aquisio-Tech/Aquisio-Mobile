package com.aquisio.aquisio_mobile

import android.Manifest
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.os.Build
import android.os.Handler
import android.os.Looper
import com.google.firebase.FirebaseApp
import com.google.firebase.FirebaseOptions
import com.google.firebase.messaging.FirebaseMessaging
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

// Ponte nativa entre o Flutter (MethodChannel) e os recursos de notificação e Firebase no Android.
class MainActivity : FlutterActivity() {
    companion object {
        const val CANAL_METODO = "aquisio/notificacoes_sistema"
        const val CANAL_ID = "aquisio_notificacoes_channel"
        private const val CANAL_NOME = "AQUISIO Notificações, Manutenção e Alçadas"
        private const val CANAL_DESCRICAO =
            "Avisos de agendamento de manutenção (aquisio-default), atualizações de status e resumo de autorizações"
        private const val REQ_PERMISSAO_NOTIFICACAO = 4102

        // Credenciais do google-services.json (projeto aquisio-tech).
        const val FIREBASE_PROJECT_ID = "aquisio-tech"
        const val FIREBASE_PROJECT_NUMBER = "419731654511"
        const val FIREBASE_APP_ID = "1:419731654511:android:2676cf5dc59fcb6bf1ca9a"
        const val FIREBASE_API_KEY = "AIzaSyAcrNgHhZZXau6qAvK8v1_SJ5qP8yufRC4"
        const val FIREBASE_STORAGE_BUCKET = "aquisio-tech.firebasestorage.app"

        // Tópico padrão para avisos de manutenção e inativação temporária do sistema.
        const val TOPICO_PADRAO_MANUTENCAO = "aquisio-default"

        @Volatile private var methodChannelAtivo: MethodChannel? = null
        @Volatile private var ultimoTokenFcm: String? = null
        // Payload da notificação tocada antes de o Flutter concluir a inicialização.
        @Volatile private var toqueNotificacaoPendente: Map<String, Any?>? = null

        // Inicializa o FirebaseApp manualmente caso o plugin google-services não tenha rodado.
        fun garantirFirebaseInicializado(context: Context): Boolean {
            return try {
                if (FirebaseApp.getApps(context).isEmpty()) {
                    val options = FirebaseOptions.Builder()
                        .setProjectId(FIREBASE_PROJECT_ID)
                        .setApplicationId(FIREBASE_APP_ID)
                        .setApiKey(FIREBASE_API_KEY)
                        .setGcmSenderId(FIREBASE_PROJECT_NUMBER)
                        .setStorageBucket(FIREBASE_STORAGE_BUCKET)
                        .build()
                    FirebaseApp.initializeApp(context, options)
                }
                true
            } catch (_: Exception) {
                false
            }
        }

        fun inscreverNoTopicoPadraoManutencao(context: Context) {
            if (!garantirFirebaseInicializado(context)) return
            try {
                FirebaseMessaging.getInstance().subscribeToTopic(TOPICO_PADRAO_MANUTENCAO)
            } catch (_: Exception) {
            }
        }

        fun criarCanalNotificacao(context: Context) {
            if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                val manager =
                    context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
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

        fun temPermissaoNotificacao(context: Context): Boolean {
            return if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU) {
                context.checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) ==
                    PackageManager.PERMISSION_GRANTED
            } else {
                true
            }
        }

        // Monta e exibe a notificação local na barra de status com ação para reabrir o aplicativo.
        fun exibirNotificacaoDoContexto(
            context: Context,
            id: Int,
            titulo: String,
            mensagem: String,
            tipo: String? = null,
            categoria: String? = null,
            topico: String? = null,
            referenciaTipo: String? = null,
            referenciaId: Int? = null
        ) {
            criarCanalNotificacao(context)
            if (!temPermissaoNotificacao(context)) return

            val intent = Intent(context, MainActivity::class.java).apply {
                flags = Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP
                putExtra("aquisio_notif_click", true)
                putExtra("id", id)
                putExtra("titulo", titulo)
                putExtra("mensagem", mensagem)
                if (tipo != null) putExtra("tipo", tipo)
                if (categoria != null) putExtra("categoria", categoria)
                if (topico != null) putExtra("topico", topico)
                if (referenciaTipo != null) putExtra("referenciaTipo", referenciaTipo)
                if (referenciaId != null) putExtra("referenciaId", referenciaId)
            }
            val flagsPending = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.M) {
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE
            } else {
                PendingIntent.FLAG_UPDATE_CURRENT
            }
            val pendingIntent = PendingIntent.getActivity(context, id, intent, flagsPending)

            val builder = if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.O) {
                android.app.Notification.Builder(context, CANAL_ID)
            } else {
                @Suppress("DEPRECATION")
                android.app.Notification.Builder(context)
            }

            val icone = context.applicationInfo.icon.takeIf { it != 0 }
                ?: android.R.drawable.ic_dialog_info

            val notificacao = builder
                .setSmallIcon(icone)
                .setContentTitle(titulo)
                .setContentText(mensagem)
                .setStyle(android.app.Notification.BigTextStyle().bigText(mensagem))
                .setAutoCancel(true)
                .setContentIntent(pendingIntent)
                .build()

            val manager =
                context.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
            manager.notify(id, notificacao)
        }

        fun notificarNovoTokenFcm(context: Context, token: String) {
            ultimoTokenFcm = token
            inscreverNoTopicoPadraoManutencao(context)
            Handler(Looper.getMainLooper()).post {
                methodChannelAtivo?.invokeMethod(
                    "onNovoTokenFcm",
                    mapOf(
                        "tokenFcm" to token,
                        "topicoPadrao" to TOPICO_PADRAO_MANUTENCAO
                    )
                )
            }
        }

        // Encaminha uma mensagem push recebida em primeiro plano para a camada Flutter.
        fun encaminharMensagemFcmParaFlutter(
            id: Int,
            titulo: String,
            mensagem: String,
            categoria: String,
            topico: String,
            referenciaTipo: String? = null,
            referenciaId: Int? = null,
            destinatarioId: Int? = null
        ) {
            Handler(Looper.getMainLooper()).post {
                methodChannelAtivo?.invokeMethod(
                    "onMensagemFcmRecebida",
                    mapOf(
                        "id" to id,
                        "titulo" to titulo,
                        "mensagem" to mensagem,
                        "categoria" to categoria,
                        "topico" to topico,
                        "referenciaTipo" to referenciaTipo,
                        "referenciaId" to referenciaId,
                        "destinatarioId" to destinatarioId
                    )
                )
            }
        }
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        // Prepara o canal de notificações, o Firebase e a inscrição no tópico global na inicialização.
        criarCanalNotificacao(this)
        garantirFirebaseInicializado(applicationContext)
        inscreverNoTopicoPadraoManutencao(applicationContext)

        // Registra o canal de comunicação entre Flutter e Android nativo.
        val canal = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, CANAL_METODO)
        methodChannelAtivo = canal
        // Verifica se o aplicativo foi aberto pelo toque em uma notificação.
        extrairToqueDeIntent(intent)

        canal.setMethodCallHandler { call, result ->
            when (call.method) {
                // Inicializa o FCM, solicita permissão no Android 13+, inscreve nos tópicos e devolve o token ao Flutter.
                "inicializarFirebase" -> {
                    solicitarPermissaoSeNecessario()
                    garantirFirebaseInicializado(applicationContext)

                    val topicoPrimario =
                        call.argument<String>("topico") ?: TOPICO_PADRAO_MANUTENCAO
                    val topicoUsuario = call.argument<String>("topicoUsuario")
                    val listaTopicos = call.argument<List<String>>("topicos").orEmpty()

                    // LinkedHashSet evita assinaturas repetidas mantendo a ordem de prioridade.
                    val topicosParaInscrever = linkedSetOf(
                        TOPICO_PADRAO_MANUTENCAO,
                        topicoPrimario
                    )
                    if (!topicoUsuario.isNullOrBlank()) {
                        topicosParaInscrever.add(topicoUsuario)
                    }
                    topicosParaInscrever.addAll(listaTopicos.filter { it.isNotBlank() })

                    try {
                        val fcm = FirebaseMessaging.getInstance()
                        fcm.isAutoInitEnabled = true
                        for (t in topicosParaInscrever) {
                            fcm.subscribeToTopic(t)
                        }
                        // Obtém o token real do aparelho de forma assíncrona.
                        fcm.token.addOnCompleteListener { task ->
                            val token: String? =
                                if (task.isSuccessful && !task.result.isNullOrBlank()) {
                                    task.result.also { ultimoTokenFcm = it }
                                } else {
                                    ultimoTokenFcm
                                }
                            result.success(
                                mapOf(
                                    "fcmAtivo" to true,
                                    "projectId" to FIREBASE_PROJECT_ID,
                                    "appId" to FIREBASE_APP_ID,
                                    "canalId" to CANAL_ID,
                                    "topicoPadrao" to TOPICO_PADRAO_MANUTENCAO,
                                    "topicoInscrito" to topicoPrimario,
                                    "topicosInscritos" to topicosParaInscrever.toList(),
                                    "tokenFcm" to token
                                )
                            )
                        }
                    } catch (_: Exception) {
                        // Em aparelhos sem Google Play Services, devolve o último token em cache.
                        val tokenFallback: String? = ultimoTokenFcm
                        result.success(
                            mapOf(
                                "fcmAtivo" to true,
                                "projectId" to FIREBASE_PROJECT_ID,
                                "appId" to FIREBASE_APP_ID,
                                "canalId" to CANAL_ID,
                                "topicoPadrao" to TOPICO_PADRAO_MANUTENCAO,
                                "topicoInscrito" to topicoPrimario,
                                "topicosInscritos" to topicosParaInscrever.toList(),
                                "tokenFcm" to tokenFallback
                            )
                        )
                    }
                }
                // Inscreve o aparelho em um tópico adicional (ex.: usuário ou perfil).
                "inscreverTopico" -> {
                    val topico = call.argument<String>("topico") ?: TOPICO_PADRAO_MANUTENCAO
                    garantirFirebaseInicializado(applicationContext)
                    try {
                        FirebaseMessaging.getInstance().subscribeToTopic(topico)
                    } catch (_: Exception) {
                    }
                    result.success(true)
                }
                // Remove a assinatura pessoal no logout sem cancelar o tópico global de manutenção.
                "cancelarInscricaoTopico" -> {
                    val topico = call.argument<String>("topico")
                    if (!topico.isNullOrBlank() && topico != TOPICO_PADRAO_MANUTENCAO) {
                        garantirFirebaseInicializado(applicationContext)
                        try {
                            FirebaseMessaging.getInstance().unsubscribeFromTopic(topico)
                        } catch (_: Exception) {
                        }
                    }
                    result.success(true)
                }
                // Solicita permissão de notificação ao usuário e retorna o status atual.
                "solicitarPermissao" -> {
                    solicitarPermissaoSeNecessario()
                    result.success(temPermissaoNotificacao(this))
                }
                // Dispara uma notificação local na barra de status a pedido do Flutter.
                "exibirNotificacao" -> {
                    val id = call.argument<Int>("id")
                        ?: (System.currentTimeMillis() % 100000).toInt()
                    val titulo = call.argument<String>("titulo") ?: "AQUISIO Mobile"
                    val mensagem = call.argument<String>("mensagem") ?: ""
                    val tipo = call.argument<String>("tipo")
                    val topico = call.argument<String>("topico")
                    val referenciaTipo = call.argument<String>("referenciaTipo")
                    val referenciaId = call.argument<Int>("referenciaId")
                    exibirNotificacaoNativa(
                        id, titulo, mensagem, tipo, topico, referenciaTipo, referenciaId
                    )
                    result.success(true)
                }
                // Entrega uma única vez os dados da notificação que abriu o aplicativo.
                "consumirNotificacaoTocada" -> {
                    val pendente = toqueNotificacaoPendente
                    toqueNotificacaoPendente = null
                    result.success(pendente)
                }
                else -> result.notImplemented()
            }
        }
    }

    // Captura a nova Intent quando a Activity já está aberta e o usuário toca em uma notificação.
    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        extrairToqueDeIntent(intent)
    }

    // Converte os extras da notificação tocada (local ou FCM) em payload padrão e notifica o Flutter.
    private fun extrairToqueDeIntent(intent: Intent?) {
        val extras = intent?.extras ?: return
        val clicouLocal = extras.getBoolean("aquisio_notif_click", false)
        val veioDoFcm = extras.containsKey("google.message_id") ||
            extras.containsKey("categoria") ||
            extras.containsKey("referencia_id")
        if (!clicouLocal && !veioDoFcm) return

        val id = extras.getInt("id", (System.currentTimeMillis() % 90000).toInt() + 50000)
        val titulo = extras.getString("titulo")
            ?: extras.getString("gcm.notification.title")
            ?: extras.getString("title")
            ?: "AQUISIO Mobile"
        val mensagem = extras.getString("mensagem")
            ?: extras.getString("gcm.notification.body")
            ?: extras.getString("body")
            ?: ""
        val tipo = extras.getString("tipo")
        val categoria = extras.getString("categoria") ?: "sistema"
        val topico = extras.getString("topico") ?: TOPICO_PADRAO_MANUTENCAO
        val referenciaTipo = extras.getString("referenciaTipo")
            ?: extras.getString("referencia_tipo")
        val referenciaId = if (extras.containsKey("referenciaId")) {
            extras.getInt("referenciaId")
        } else {
            extras.getString("referencia_id")?.toIntOrNull()
        }

        // Limpa marcadores para impedir reprocessamento do mesmo clique em futuras rotações/resumos.
        intent.removeExtra("aquisio_notif_click")
        intent.removeExtra("google.message_id")

        val payload = mapOf(
            "id" to id,
            "titulo" to titulo,
            "mensagem" to mensagem,
            "tipo" to tipo,
            "categoria" to categoria,
            "topico" to topico,
            "referenciaTipo" to referenciaTipo,
            "referenciaId" to referenciaId
        )

        toqueNotificacaoPendente = payload
        Handler(Looper.getMainLooper()).post {
            methodChannelAtivo?.invokeMethod("onNotificacaoTocada", payload)
        }
    }

    // Evita manter referência ao MethodChannel após a destruição da Activity.
    override fun onDestroy() {
        if (methodChannelAtivo != null) {
            methodChannelAtivo = null
        }
        super.onDestroy()
    }

    // Solicita a permissão POST_NOTIFICATIONS no Android 13+ quando ainda não concedida.
    private fun solicitarPermissaoSeNecessario() {
        if (Build.VERSION.SDK_INT >= Build.VERSION_CODES.TIRAMISU &&
            !temPermissaoNotificacao(this)
        ) {
            requestPermissions(
                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                REQ_PERMISSAO_NOTIFICACAO
            )
        }
    }

    // Verifica permissão e delega a exibição na barra de status para exibirNotificacaoDoContexto.
    private fun exibirNotificacaoNativa(
        id: Int,
        titulo: String,
        mensagem: String,
        tipo: String? = null,
        topico: String? = null,
        referenciaTipo: String? = null,
        referenciaId: Int? = null
    ) {
        if (!temPermissaoNotificacao(this)) {
            solicitarPermissaoSeNecessario()
            return
        }
        exibirNotificacaoDoContexto(
            context = this,
            id = id,
            titulo = titulo,
            mensagem = mensagem,
            tipo = tipo,
            topico = topico,
            referenciaTipo = referenciaTipo,
            referenciaId = referenciaId
        )
    }
}
