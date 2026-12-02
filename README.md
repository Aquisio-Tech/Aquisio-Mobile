# AQUISIO Mobile - Solicitações e Autorizações de Compra

## 1. Apresentação do Software

O **AQUISIO Mobile** é a versão para celular do AQUISIO, sistema web de compras e cotações. O sistema web concentra todo o ciclo de compras (cadastros, cotações, ordens de compra e notas fiscais). O aplicativo fica com as tarefas que o funcionário e o gestor precisam resolver longe do computador: pedir produtos, acompanhar o andamento dos pedidos e autorizar o que está aguardando aprovação.

O app usa a mesma API e o mesmo banco online do sistema web. No aparelho fica guardado apenas o necessário para que ele continue funcionando sem internet.

### O que o app faz:
O usuário entra com o mesmo e-mail e senha do AQUISIO e, a partir daí, vê apenas o que o seu perfil permite. As funcionalidades são:
- **Acesso:** login, recuperação de senha por e-mail, troca de senha e escolha do estabelecimento quando o usuário estiver vinculado a mais de um.
- **Início:** resumo com a quantidade de solicitações do departamento em cada status, as pendências de autorização e as notificações não lidas, com atalho para cada lista.
- **Busca de produtos:** pesquisa por código, nome ou descrição, com busca aninhada de categoria.
- **Solicitações:** criação, edição e acompanhamento das solicitações do próprio departamento, com a opção de repetir uma solicitação anterior.
- **Autorização de solicitações:** o gerente do departamento autoriza ou retira a autorização das solicitações da sua equipe (em aba separada com filtros *Para autorizar* e *Para desautorizar*, sem permitir criar, editar ou cancelar pedidos pela tela de autorização).
- **Autorização de ordens de compra:** o gerente de compras autoriza ou retira a autorização das ordens montadas pelos compradores, antes do envio ao fornecedor ou lançamento em nota fiscal.
- **Notificações:** central de avisos do sistema, contador de não lidas, acesso ao registro relacionado e notificações push pelo Firebase Cloud Messaging. Sempre que o sistema web gera uma notificação para o usuário, como solicitação autorizada ou ordem de compra enviada, o servidor envia o push para o celular, mesmo com o app fechado. O resumo de pendências para gerentes é uma notificação local que o app gera quando executa a verificação, normalmente logo após a sincronização, com frequência personalizável. Ele não é disparado com o app fechado.
- **Perfil:** dados do usuário, troca de estabelecimento ativo (online), troca de senha, personalização da frequência das notificações no celular, sincronização manual e saída do app.

### Perfis atendidos:
| Perfil | O que aparece no app |
|---|---|
| Funcionário (solicitante) | Início, busca de produtos, solicitações do próprio departamento, notificações e perfil |
| Gerente de departamento | Tudo o que o funcionário vê, mais a autorização das solicitações do departamento que gerencia |
| Gerente de compras | Tudo o que o gerente de departamento vê, mais a autorização das ordens de compra dos compradores do seu departamento |

Compradores e administradores também podem usar o app. Nesse caso, a lista de solicitações mostra todas as solicitações do estabelecimento, e não só as do próprio departamento.

### Acesso
1. **Login:** e-mail e senha, validados pelo servidor. Só usuários ativos entram. Depois de várias tentativas inválidas seguidas, o acesso fica bloqueado temporariamente e o aviso aparece na própria tela. Quando o usuário marca **Lembrar-me**, a sessão fica salva no aparelho, então ao abrir o app de novo não é preciso entrar outra vez, mesmo sem internet. Se a sessão expirar, o app pede o login novamente sem perder as solicitações que ainda aguardam envio.
2. **Esqueci minha senha:** na tela de login, o usuário informa o e-mail e o app solicita o envio do link de redefinição. O link recebido abre a página de redefinição do AQUISIO no navegador, onde o usuário cadastra a nova senha. Por segurança, a resposta é sempre a mesma, exista ou não o e-mail informado.
3. **Troca de senha:** no perfil, informando a senha atual e a nova. A nova senha segue as regras mínimas do sistema (12 caracteres, letras maiúsculas e minúsculas, números e símbolos), e o app mostra enquanto o usuário digita quais regras ainda faltam.
4. **Estabelecimento:** se o usuário estiver vinculado a mais de um estabelecimento (matriz ou filiais), escolhe em qual vai trabalhar logo após o login e pode trocar depois pelo perfil (com conexão ativa à internet para carregar os dados da unidade). Os dados exibidos são sempre os do estabelecimento ativo.

### Busca de produtos (busca aninhada)
A busca é usada ao adicionar itens na solicitação e filtra a lista a cada caractere digitado, por código, nome ou descrição. Antes de digitar, aparecem no topo os produtos que o usuário pediu recentemente.

O filtro de categoria abre uma segunda busca dentro da primeira. Nela o usuário pesquisa a categoria pelo nome e, ao escolher uma, volta para a busca de produtos já filtrada por ela. O botão voltar do aparelho retorna um nível sem perder o que já foi digitado. A busca usa o catálogo guardado no aparelho e funciona sem internet. Somente produtos ativos aparecem para novos pedidos.

### Solicitações
- **Nova solicitação:** departamento e solicitante são preenchidos automaticamente com os dados da sessão. O usuário informa a justificativa e adiciona os itens pela busca de produtos, com quantidade e observação. Para salvar, a solicitação precisa ter justificativa, ao menos um item e quantidade maior que zero em todos os itens.
- **Repetir solicitação:** a partir de uma solicitação anterior, cria uma nova com os mesmos itens e quantidades, que podem ser ajustados antes de salvar. Produtos que foram inativados ficam de fora, com aviso.
- **Acompanhamento:** lista com filtro por status (aberto, autorizado, concluído e cancelado) e busca pelo número. O detalhe mostra a capa (número, data de abertura, solicitante, justificativa, status e, quando houver, data e responsável pela autorização) e os itens com produto, quantidade e observação.
- **Edição e cancelamento:** enquanto a solicitação estiver aberta, o solicitante pode editar a justificativa e os itens e cancelar itens específicos. O último item ativo não pode ser cancelado sozinho: para isso, o solicitante usa "Cancelar solicitação", que exige o motivo do cancelamento. Uma solicitação que ainda aguarda envio só tem itens cancelados depois da sincronização.
- **Sem internet:** a solicitação criada ou editada sem conexão aparece marcada como **aguardando envio** e recebe o número definitivo assim que chega ao servidor.

### Autorização de solicitações (gerente de departamento)
A Central de Autorizações separa **Solicitações** e **Ordens de Compra** em duas abas superiores e traz os filtros **Para autorizar** e **Para desautorizar**. Na aba de Solicitações, são listadas as solicitações abertas do departamento sob responsabilidade do gerente, da mais antiga para a mais recente. No detalhe (`modoAutorizacao`), o gerente confere solicitante, justificativa e itens (sem botões de criar, editar, repetir ou cancelar), e pode:
- **Autorizar** a solicitação, liberando os itens para o setor de compras;
- **Retirar a autorização**, enquanto a solicitação ainda estiver com status autorizado, antes de entrar em cotação.

A data e o responsável pela autorização ficam registrados na solicitação.

### Autorização de ordens de compra (gerente de compras)
Na aba de Ordens de Compra, são listadas as ordens em aberto ou autorizadas montadas pelos compradores. O detalhe mostra o fornecedor, o comprador responsável, a data de emissão, os itens (produto, quantidade, preço unitário, condição de pagamento, prazo de entrega e subtotal) e o valor total. O gerente pode:
- **Autorizar** a ordem, liberando o envio ao fornecedor;
- **Retirar a autorização**, enquanto nenhum item da ordem tiver sido lançado em nota fiscal (`parcial` ou `atendido`).

### Notificações
- O contador de não lidas aparece no ícone de notificações e na tela inicial.
- A lista vai da mais recente para a mais antiga. Cada notificação abre em detalhe e pode ser marcada como lida, uma a uma ou todas de uma vez (funcionando também em modo offline com envio posterior via fila FIFO). O usuário vê apenas as próprias notificações.
- Do detalhe, o usuário abre a solicitação ou a ordem de compra relacionada quando o app identifica o número do documento na mensagem. Se não identificar, abre a lista correspondente.
- As notificações são as mesmas geradas pelo sistema web, como solicitação do departamento autorizada ou com item cancelado e ordem de compra autorizada, aceita ou recusada.
- **Notificações push (Firebase):** ao entrar, o app inscreve o aparelho em dois tópicos do Firebase, o do usuário (`aquisio_empresa_<empresa>_usuario_<id>`, ou `aquisio_fcm_usuario_<id>` quando o usuário não tem empresa vinculada) e o da empresa (`aquisio_empresa_<empresa>`). Cada notificação criada pelo sistema web é enviada pelo servidor a esses tópicos pela API HTTP v1 do Firebase Cloud Messaging e aparece na barra do aparelho mesmo com o app fechado. Ao tocar nela, o app abre a notificação. Desativar as notificações no Perfil cancela essas inscrições. Ao tocar em **Sair**, elas também são canceladas. Fechar o app não cancela as inscrições. O tópico `aquisio-default`, de avisos de manutenção, permanece inscrito.
- **Resumo para gerentes (notificação local):** sempre que o app executa a verificação após a sincronização, ele avisa quantas solicitações e ordens aguardam autorização, na frequência escolhida na aba **Perfil**. Esse aviso depende de o app ter sido executado e não é agendado no Android.

### Funcionamento sem internet
| Funcionalidade | Sem internet |
|---|---|
| Primeiro login | Precisa de internet |
| Abrir o app já logado | Funciona (sessão restaurada do armazenamento local / SQLite) |
| Buscar produtos | Funciona, com o catálogo guardado no aparelho |
| Criar e editar solicitação aberta | Funciona; fica aguardando envio |
| Acompanhar solicitações e ordens | Funciona, com os dados da última sincronização |
| Ler notificações e marcar como lida | Funciona; a leitura é enviada depois |
| Autorizar, retirar autorização ou trocar estabelecimento | Precisa de internet, porque depende da situação atual do documento/unidade no servidor |
| Esqueci minha senha e troca de senha | Precisa de internet |

A sincronização acontece ao abrir o app, quando a conexão volta, ao puxar uma lista para baixo e periodicamente enquanto o app estiver aberto. Primeiro são enviadas as operações pendentes, na ordem em que foram feitas. Depois são baixados o catálogo de produtos, as solicitações, as ordens de compra e as notificações. Se o servidor recusar uma operação (por exemplo, um produto inativado depois que o pedido foi feito), a solicitação fica marcada com erro e o motivo aparece para o usuário corrigir.

Uma faixa no topo da tela avisa quando o app está sem conexão e mostra o horário da última atualização.

### Banco de dados local
O banco do aparelho é um SQLite que guarda apenas o necessário para o app funcionar sem internet. Os dados vêm do banco online pela API e são atualizados a cada sincronização. O banco online continua sendo a fonte oficial.

| Tabela | O que guarda | Principais campos |
|---|---|---|
| `sessao` | Usuário logado e contexto de trabalho | usuario_id, nome, email, perfil, permissoes, departamento_id, departamento_nome, estabelecimento_id, estabelecimento_nome, ultima_sincronizacao |
| `categoria` | Categorias usadas na busca aninhada | id, nome, status |
| `produto` | Catálogo para busca e itens das solicitações | id, codigo, nome, descricao, categoria_id, unidade_sigla, status |
| `solicitacao` | Capa das solicitações do departamento | id_local, id_servidor, numero, departamento_id, solicitante_nome, justificativa, status, data_abertura, data_autorizacao, autorizado_por, motivo_cancelamento, situacao_envio |
| `solicitacao_item` | Itens de cada solicitação | id_local, solicitacao_id, id_servidor, numero_item, produto_id, quantidade, observacao, status |
| `ordem_compra` | Ordens que o gerente de compras autoriza | id, numero, fornecedor_nome, comprador_nome, data_emissao, valor_total, status, data_autorizacao |
| `ordem_compra_item` | Itens de cada ordem de compra | id, ordem_compra_id, produto_id, quantidade, preco_unitario, condicao_pagamento, prazo_entrega, subtotal, status |
| `notificacao` | Notificações do usuário | id, assunto, mensagem, categoria, lida, data, data_leitura, referencia_tipo, referencia_id |
| `fila_sincronizacao` | Operações feitas sem internet aguardando envio | id, operacao, entidade, registro_id, dados, tentativas, ultimo_erro, criado_em |

Ficam fora do aparelho os fornecedores (na ordem de compra aparece só o nome), as cotações e propostas, as notas fiscais, o histórico completo de alterações e os demais usuários. O token de acesso não é gravado no SQLite. Ele fica em um arquivo privado do app e só é mantido quando o usuário marca **Lembrar-me**. Ao tocar em **Sair**, os dados locais são apagados e, se ainda houver solicitações aguardando envio, o app avisa antes.

*Nota: o cadastro de produtos e fornecedores, as cotações, a emissão das ordens de compra e as notas fiscais continuam sendo feitos no sistema web. O app consulta e autoriza, mas não substitui essas telas.*

---

## 2. Instruções de Execução (Como Rodar)

Para executar o projeto em sua máquina local, certifique-se de ter o ambiente Flutter devidamente configurado. O app já vem configurado com o endereço da API online do AQUISIO, então basta ter internet no primeiro login. Em seguida, siga os passos abaixo:

1. Clone o repositório ou acesse a pasta raiz do projeto através do seu terminal.
2. Baixe e atualize as dependências do projeto executando o comando:
   ```bash
   flutter pub get
   ```
3. Conecte um dispositivo físico ou inicie um emulador Android/iOS.
4. Execute os testes automatizados utilizando:
   ```bash
   flutter test
   ```
5. Execute a aplicação utilizando o comando:
   ```bash
   flutter run
   ```
6. Durante a execução, utilize o comando de **Hot Reload** (tecla `r` no terminal ou `Ctrl + S` na IDE) para visualizar as alterações instantaneamente sem precisar recompilar todo o aplicativo.

*Nota: para apontar o app para outro servidor da API, como um ambiente de testes, informe o endereço na execução: `flutter run --dart-define=API_URL=https://endereco-da-api/api`.*

---

## 3. Divisão de Tarefas

| Integrante | Responsabilidades |
|---|---|
| Elenilton | Inicialização do projeto e requisitos, arquitetura em camadas, models e mapeamento da API, banco SQLite com os DAOs das 9 tabelas, repositories e integração offline, formulário de solicitações, busca de produtos, refinamento da Central de Autorizações, restauração de sessão e limpeza no logout |
| Giovana | Tela de login, recuperação de senha, tela inicial, listagem e detalhe de solicitações, telas de autorização de solicitações e ordens de compra, testes de widget, preferências de notificação no perfil e trava offline de unidade |
| Matheus Vieira | Integração do app com a API (login, produtos, categorias, solicitações e notificações) e notificações no celular com Firebase e controle de frequência |

## 4. Declaração de Uso de Inteligência Artificial

Durante o desenvolvimento, o grupo utilizou ferramentas de inteligência artificial (como apoio em revisão de código, sugestão de trechos, depuração e redação da documentação). Todo código gerado ou sugerido foi revisado, testado e adaptado pelos integrantes, que são capazes de explicar e modificar qualquer parte do projeto.
