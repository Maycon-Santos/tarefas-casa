# 🏠✅ Tarefas de Casa

App pessoal para **registrar as tarefas de casa que você fez no dia** e **ser lembrado delas**, com data e hora de cada registro. Funciona no **celular (Android)** e no **PC (Linux)**, que **se sincronizam pela rede de casa**. Nenhum dado vai para a nuvem.

## O que ele faz

- **Lista do dia**: toque para marcar como feita (fica registrada a hora exata). Também dá para **pular** com um motivo rápido ("era a vez dela", "não precisou hoje", "deixei para amanhã").
- **Sempre visível**
  - Android: **widget na tela inicial** com o progresso, a próxima tarefa e um botão **✓ Feito** que marca sem abrir o app.
  - Linux: **ícone na bandeja do sistema**. O menu mostra as pendentes, e clicar numa delas marca como feita. Fechar a janela só esconde o app. Ele inicia sozinho com o computador.
- **Lembretes inteligentes**: no começo, o app lembra num horário padrão por período (manhã 9h, tarde 15h, noite 20h). Depois de 3 registros, passa a lembrar no **horário em que você costuma fazer** cada tarefa (a mediana dos últimos 30 dias).
  - Aviso de **atrasada** quando a tarefa passa bem do seu horário de costume.
  - **Resumo do fim do dia** (21:30, configurável) com o que ficou pendente.
  - **Silêncio** das 23h às 7h (configurável).
  - Lembretes do mesmo horário vêm agrupados numa notificação só. Quando a notificação é de uma tarefa só, ela tem o botão **✓ Feito**.
- **Histórico**: calendário da semana (feita ✓, pulada ↷ ou esquecida ✗), registro com data e hora, e estatísticas (% da semana e do mês, dias seguidos com tudo concluído e as tarefas mais esquecidas).
- O "dia" começa às **04:00**. Lavar a louça à 00:30 conta para o dia anterior.
- Você pode voltar até 7 dias na tela principal para marcar algo que esqueceu de registrar. Esses registros não entram no aprendizado de horários.

## Instalação

Os instaladores são gerados automaticamente a cada atualização e ficam em **Releases → "Versão mais recente"**.

### Linux (PC)

```bash
tar xzf tarefas-casa-linux.tar.gz
```

```bash
cd tarefas-casa-linux && ./install.sh
```

Ele instala para o seu usuário (sem `sudo`), cria o atalho no menu e liga a inicialização automática.

> **GNOME:** o ícone da bandeja precisa da extensão *AppIndicator*. O Ubuntu já vem com ela. No KDE e na maioria dos outros ambientes, funciona direto.
>
> **Firewall:** se o `ufw` ou o `firewalld` estiver ativo, o instalador mostra o comando para liberar as portas 47821/tcp e 47822/udp.

### Android (celular)

1. Baixe `tarefas-casa.apk` no celular e abra o arquivo. Se pedir, permita "instalar apps desta fonte".
2. Abra o app e permita as notificações.
3. Adicione o widget: toque e segure na tela inicial → **Widgets** → **Tarefas de Casa**.
4. Recomendado: em Configurações do Android → Apps → Tarefas de Casa → Bateria, escolha **Sem restrições**. Assim os lembretes chegam na hora certa.

## Parear o PC e o celular (só uma vez)

1. No **PC**: Configurações → **Parear novo aparelho**. Um QR code aparece.
2. No **celular**, conectado ao mesmo Wi-Fi: Configurações → **Parear novo aparelho** → **Escanear**, e aponte para o QR code.
3. Pronto. A partir daí, os dois se encontram sozinhos na rede e trocam o que mudou.

### Como funciona a sincronização

- Cada aparelho anuncia "estou aqui" na rede local (broadcast UDP, porta 47822). O par responde e os dados são trocados por HTTP (porta 47821).
- Tudo é **criptografado** (ChaCha20-Poly1305) com uma chave combinada no pareamento. Outros aparelhos na rede não conseguem ler nem alterar nada.
- Cada registro tem um identificador único e uma data de alteração. Se você marcar tarefas no celular e no PC com eles desconectados, ao se reencontrarem tudo se junta, sem duplicar e sem perder nada. "Desfazer" também é sincronizado.
- O PC fica sempre escutando. O celular sincroniza **quando o app está aberto** (ao abrir, a cada 15 s e após cada mudança). O Android limita a rede de apps em segundo plano, então marcar pelo widget ou pela notificação só aparece no PC quando você abrir o app no celular.

## Onde ficam os dados

Os dados ficam só nos seus aparelhos, num arquivo JSON:

- Linux: `~/.local/share/br.casa.tarefas.tarefas_casa/`
- Android: no armazenamento interno do app

## Desenvolvimento

O repositório guarda só o código do app e os arquivos nativos personalizados: o widget e o manifesto do Android, além dos ícones. O resto das pastas `android/` e `linux/` é gerado pelo `tool/bootstrap.sh`, que roda `flutter create` e aplica os ajustes de `tool/patch_platforms.py`.

```bash
tool/bootstrap.sh
```

```bash
flutter test
```

```bash
flutter run -d linux
```

Para compilar no Linux, instale as dependências de build:

```bash
sudo apt-get install clang cmake ninja-build pkg-config libgtk-3-dev libx11-dev libxi-dev
```

Estrutura:

```
lib/core/       lógica pura e testada: modelo, fusão, aprendizado, avisos, estatísticas
lib/app/        armazenamento local
lib/sync/       descoberta na rede, pareamento e criptografia
lib/platform/   notificações, widget do Android, bandeja do Linux
lib/ui/         telas
android/app/src/main/   widget (Kotlin + layout) e manifesto
tool/signing/   chave de assinatura do APK (fixa, para atualizar sem desinstalar)
```
