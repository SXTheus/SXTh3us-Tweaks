# SXTh3us Tweaks

Pós-formatação para **Windows 11**: Windows limpo, sem telemetria e ajustado para jogos, gravação e edição de vídeo. Tudo em um painel PowerShell + WPF, sem instalar nada, em **português ou inglês**, com **Desfazer** de verdade.

![Interface do SXTh3us Tweaks](docs/preview.png)

| Arquivo | Para que serve |
|---|---|
| `SXTh3us-Tweaks.ps1` | O painel: ajustes, limpeza, saúde do PC, instalador de apps e tema. Roda em qualquer Windows 11. |
| `SXTh3us-Tweaks.cmd` | Abre o painel com dois cliques (fica na mesma pasta do `.ps1`). |
| `autounattend/autounattend.xml` | Instalação do Windows sem perguntas, já sem bloatware e sem telemetria. |

> [!WARNING]
> Mexe em configurações do sistema. Antes de aplicar, o painel cria um ponto de restauração e guarda o valor anterior de cada ajuste para o **Desfazer ajustes**. Cada item tem uma **tag de risco** e um botão **Detalhes técnicos** que mostra exatamente o que ele muda. Use por sua conta e risco.

---

## Como usar

**Pelo PowerShell** (não precisa abrir como Administrador):

```powershell
irm https://raw.githubusercontent.com/SXTheus/SXTh3us-Tweaks/main/SXTh3us-Tweaks.ps1 | iex
```

**Com dois cliques:** baixe o projeto (**Code > Download ZIP**), extraia e abra `SXTh3us-Tweaks.cmd`. Se o Windows perguntar, clique em **Executar**.

O painel pede Administrador sozinho e abre no Windows PowerShell 5.1 (64 bits), mesmo se for chamado pelo PowerShell 7. Em **Ferramentas > Atalho na área de trabalho** ele cria um ícone para abrir direto, sem PowerShell.

### Modos

Na tela **Início**, escolha um modo e clique em **Aplicar**. O modo escolhido fica destacado e os itens ficam marcados nas abas, para revisar antes se quiser. O que já está ativo no PC é pulado e o que não se aplica (ex.: Wi-Fi num PC sem Wi-Fi) fica desligado.

| Modo | O que entra |
|---|---|
| **Seguro** | Telemetria (Windows, Edge, Office, NVIDIA e ferramentas de dev), anúncios, IA, Widgets, pesquisa sem Bing, permissões de apps, energia, Modo de Jogo, HAGS, pagefile, Explorador, menus sem atraso, Windows Update sem drivers, rede, mouse, extensões de arquivo visíveis e limpeza de temporários |
| **Balanceado** | Seguro + prioridade do app em primeiro plano, Superfetch, apps em segundo plano, Relatório de Erros, Iniciar limpo, sem arquivos recentes, Edge leve, telemetria do Chrome/Brave/Firefox, USB sem suspensão, menu clássico, remoção de apps de fábrica e limpeza do sistema. Não mexe em segurança nem em anti-cheat |
| **Completo** | Balanceado + isolamento de núcleo (VBS) desligado, Windows Update manual, DNS mais rápido, Brave leve, barra de tarefas minimalista, efeitos visuais leves, otimização do disco, limpeza de componentes do Windows, remoção do OneDrive e busca de atualizações (se achar alguma, abre o Windows Update no fim) |

Itens **Opcional** nunca entram sozinhos: indexação da pesquisa, notificações, esconder Recomendados e compressão de memória (com 32 GB de RAM ou mais ela entra no Completo). Antes de aplicar, a confirmação lista os itens de risco médio e alto. Depois de aplicar, o painel pergunta se quer **reiniciar agora ou depois**.

---

## Abas

Cada item diz o que faz em uma frase e mostra uma **tag de risco**, com o motivo escrito logo abaixo:

| Tag | O que significa |
|---|---|
| **RISCO BAIXO** | Nada quebra. Dá para desfazer a qualquer momento |
| **RISCO MÉDIO** | Muda algo que você pode notar no dia a dia (ex.: programas abrem mais devagar num HD) |
| **RISCO ALTO** | Reduz a proteção do Windows ou pode impedir algum jogo ou app de funcionar. Só o isolamento de núcleo |

Outros selos: **✓ ATIVO** (já está aplicado), **N/A** (não se aplica ao PC) e **REINICIAR**. **Detalhes técnicos** abre o que muda no registro. A **busca** no topo da lateral (ou `Ctrl+F`) acha qualquer ajuste ou app e leva até ele.

### Desempenho

Energia no máximo (Alto desempenho, sem Core Parking, PC que **nunca suspende**, tela em Nunca, 10 ou 30 min e sem hibernação), sem Power Throttling, HAGS, Modo de Jogo ligado e Game Bar desligada, jogos em janela com flip model, pagefile para jogos pesados, Superfetch/Prefetch, otimização do disco e isolamento de núcleo.

Também: prioridade do app em primeiro plano (`Win32PrioritySeparation`: 26 hex (38), 28 hex (40), 24 hex (36) ou padrão) e compressão de memória.

**Pagefile:** ports pesados e a compilação de shaders podem pedir mais de 20 GB de memória virtual. Em **Auto**: 32 GB com até 16 GB de RAM, 24 GB com até 32 GB e 16 GB acima disso.

**Ryzen X3D com 2 CCDs** (7900X3D, 7950X3D, 9900X3D, 9950X3D) continua no plano Equilibrado: o driver da AMD usa o estacionamento de núcleos para mandar o jogo ao CCD com 3D V-Cache. **Notebook** mantém o plano e muda só os valores na tomada.

### Privacidade

Telemetria do Windows no mínimo, tarefas e serviços de telemetria, anúncios no Iniciar e na tela de bloqueio, Copilot, Recall, Click to Do e IA do Paint e do Bloco de Notas, Widgets, pesquisa só no PC, permissões de apps (**microfone e câmera continuam liberados**), apps em segundo plano, Relatório de Erros e indexação da pesquisa (opcional).

Telemetria de apps: **Edge, Chrome, Brave, Firefox, Office, Visual Studio/VS Code/.NET/PowerShell 7 e NVIDIA**. Cada uma só aparece ativa se o programa estiver instalado.

> No Home e no Pro, `AllowTelemetry = 0` vale como nível **Obrigatório**, o mínimo dessas edições. Navegadores mostram "gerenciado pela organização": é só o aviso de que existem políticas aplicadas.

### Interface

Iniciar limpo e compacto, barra de tarefas minimalista, **Finalizar tarefa** na barra, Explorador abrindo em Este Computador, sem histórico de arquivos recentes, notificações (opcional), menus sem atraso, efeitos visuais leves e Windows Update sem drivers, sem P2P e **manual** (só baixa e instala quando você clica).

Na hora, sem reiniciar: Iniciar à esquerda, extensões de arquivo, arquivos ocultos e **menu clássico** do botão direito.

### Rede e input

Placa Ethernet e Wi-Fi sem economia de energia, DNS mais rápido, mouse sem aceleração, Teclas de Aderência desligadas e USB/HID sem suspensão. Ajustes de rede "milagrosos" (Nagle, pilha TCP, Interrupt Moderation) ficaram de fora: o ganho no ping é pequeno demais para medir, e a maioria dos jogos usa UDP, que o Nagle nem afeta.

**Testes (só leitura):** ping para o roteador, Cloudflare e Google com jitter e perda, velocidade de download e **comparação de DNS** (Cloudflare, Google, Quad9, OpenDNS e o seu atual). O botão **Usar o mais rápido** só troca se a diferença valer a pena e mantém DNS da sua rede (Pi-hole, AdGuard Home). DNS não muda o ping dos jogos: só o tempo para abrir sites e conectar.

### Apps

Um botão **Instalar** por app, um de cada vez, pelo **winget** (fonte oficial, instalação silenciosa). O que já está no PC aparece como **INSTALADO** e o painel pergunta ao winget se há versão nova: se estiver em dia, o botão vira **✓ Atualizado** e fica travado; se não, mostra **ATUALIZAÇÃO DISPONÍVEL** e o botão **Atualizar**.

| Categoria | Apps |
|---|---|
| Placa de vídeo | NVIDIA App, NVCleanstall, NVIDIA Profile Inspector, Display Driver Uninstaller (em `C:\DDU`) |
| Navegadores | Brave, Firefox, Google Chrome |
| Jogos e chat | Steam, Epic Games, EA app, Ubisoft Connect, Discord |
| Gravação e mídia | OBS Studio, VLC |
| Monitoramento | MSI Afterburner + RTSS, Quick CPU, HWiNFO |
| Utilitários | 7-Zip, WinRAR, Windhawk, FileZilla |
| Bibliotecas | Visual C++ 2005 a 2022 (os 12 pacotes oficiais, x86 e x64) |

O FileZilla não está no winget e o instalador padrão do site traz ofertas de outros programas: o botão abre a página oficial com a versão sem extras.

**Remover:** remoção recomendada em um clique (Notícias, Clima, Clipchamp, Copilot, Outlook novo, Teams, Dicas e afins), OneDrive e uma lista com o que está instalado para escolher. Store, Xbox, Fotos, Calculadora, Bloco de Notas e Edge não entram na recomendada. Os **serviços do Xbox continuam**: Game Pass e login nos jogos funcionam.

**Driver NVIDIA sem o NVIDIA App:** abra o **NVCleanstall**, escolha *Install best driver for my hardware*, deixe só *Display Driver* (e *HD Audio* se usar som pelo monitor) e marque *Disable Installer Telemetry & Advertising* e *Perform a clean installation*.

### Tema

O que a tela de Personalização do Windows espalha em várias páginas, num lugar só:

- **Cor principal** (barra ou 13 cores prontas): muda a cor do painel e gera um **wallpaper escuro no próprio PC** (sem download), na resolução do monitor: Anéis, Ondas, Hexágonos, Aurora ou Minimal.
- **Tema do Windows** e **tema dos apps**, claro ou escuro, separados.
- **Cor na barra de tarefas e no Iniciar** e **cor nas barras de título e bordas**, separadas. Desligar as duas volta o azul padrão do Windows.
- **Transparência**.

Tudo muda na hora, sem reiniciar.

### Limpeza

**Analisar** mostra quanto cada item ocupa antes de apagar. **Limpar tudo** usa só o que é seguro: temporários, Lixeira, downloads do Windows Update, Otimização de Entrega, Prefetch, shaders (DirectX, NVIDIA e AMD), miniaturas, relatórios de erro, despejos de memória, logs, componentes antigos do Windows (`DISM /StartComponentCleanup`) e cache dos navegadores.

Só manual, com aviso: drivers antigos do DriverStore, `Windows.old`, e cookies, histórico e sessão do Edge, Chrome, Brave e Firefox (favoritos e senhas ficam).

### Saúde

Um check-up que **só lê**, e corrige com um clique quando você manda: Firewall, antivírus e políticas que desligam o Defender, UAC, serviços essenciais desativados, arquivo `hosts` bloqueando a Microsoft, Windows Update ou Store bloqueados, pagefile desligado, HPET forçado, `LargeSystemCache`, TDR, proteções da CPU desligadas, plano Economia de energia, CPU limitada, TRIM, disco com problema ou quase cheio, pente de memória único, RAM sem XMP/EXPO, monitor abaixo da taxa máxima, driver de vídeo ausente ou antigo, reinício pendente e programas demais na inicialização. Pega o que outros "otimizadores" deixaram para trás.

### Ferramentas

Limpar memória RAM (use antes de abrir o jogo, não com ele aberto), reiniciar o Explorer, otimizar o disco, procurar atualizações, reparar o Windows (`DISM /RestoreHealth` + `sfc /scannow`), ponto de restauração, nome de usuário e senha, atalho na área de trabalho e **Desfazer ajustes**.

---

## Desfazer

- **Ferramentas > Desfazer ajustes** volta registro, serviços, tarefas agendadas, boot, pagefile, energia, rede e DNS ao que eram antes, do mais novo para o mais antigo.
- Os valores anteriores ficam em `%ProgramData%\SXTh3us\undo` e o log de cada execução em `%ProgramData%\SXTh3us\logs`.
- **Não voltam:** apps removidos (reinstale pela Microsoft Store) e arquivos apagados na limpeza.
- Se algo der muito errado, use o **ponto de restauração**: `rstrui.exe`.

## O que o projeto NÃO faz

- Não desliga Defender, Firewall, SmartScreen, UAC ou Microsoft Store, nem desativa o Windows Update (o modo manual só deixa você decidir quando instalar).
- Não desliga as proteções de CPU (Spectre/Meltdown).
- Não remove Edge, Store, Fotos, Calculadora ou Bloco de Notas, nem os serviços do Xbox.
- Não mexe no driver nem nas configurações da NVIDIA/AMD.
- Não baixa nada fora do winget, da Microsoft Store e dos sites oficiais; não coleta dados e não precisa de conta.

---

## autounattend.xml

Instala o Windows 11 em pt-BR sem perguntas e já aplica, durante a instalação: debloat, OneDrive fora, telemetria mínima, sem anúncios, Copilot, Recall e Widgets desligados, pesquisa sem Bing, Windows Update sem drivers, VBS/HVCI desligados, HAGS, mouse sem aceleração, Modo de Jogo, menu de contexto clássico e energia em Alto desempenho com tela e suspensão em Nunca. Na primeira entrada, o **painel abre sozinho** (precisa de internet) e oferece trocar o nome e colocar senha, com botão **Pular**.

**Como usar:** crie o pendrive com a [Ferramenta de Criação de Mídia](https://www.microsoft.com/pt-br/software-download/windows11) e copie `autounattend.xml` para a **raiz** do pendrive. No Rufus, desmarque todas as opções da janela de personalização do Windows.

| Ponto | Como está |
|---|---|
| Disco | Escolha manual: nada é apagado ou formatado sozinho |
| Conta | Local, Administrador, **sem senha** e com logon automático. Nome `SXTh3us` (vira a pasta `C:\Users\SXTh3us`) e nome de exibição `SXTh3us - Tweaks` |
| Chave | Chave **genérica pública** do Windows 11 Pro: só escolhe a edição, **não ativa**. A ativação vem da licença digital do PC ou da sua chave |
| Drivers | O Windows Update não instala drivers. Tenha o **driver de rede/Wi-Fi** num pendrive se a placa não for reconhecida |
| Teclado | Português (Brasil) com layout **Estados Unidos-Internacional** |
| Requisitos | TPM 2.0, Secure Boot e RAM verificados normalmente (nenhum bypass) |

Para personalizar, edite o XML:

- **nome da conta:** `<Username>`, `<Name>` e `<DisplayName>` (no `<Name>`, evite espaços: ele vira o nome da pasta do usuário);
- **senha:** preencha os dois `<Value>` de senha (AutoLogon e LocalAccount) com a mesma senha, ou coloque depois pelo painel;
- **teclado ABNT2:** troque `0416:00020409` por `0416:00010416` nos dois `<InputLocale>` e no comando de teclado;
- **fork:** troque o endereço do comando que abre o painel pelo do seu repositório.

---

## Checklist fora do Windows

O que mais pesa no desempenho não é registro:

- [ ] **BIOS atualizada** e perfil de memória **EXPO/XMP** ligado.
- [ ] **Resizable BAR** e **Above 4G Decoding** ligados; **CSM** desligado.
- [ ] **Driver de chipset** do site da AMD/Intel ou do fabricante da placa-mãe.
- [ ] Monitor na **taxa máxima** (a aba Saúde avisa) e cabo **DisplayPort ligado na placa de vídeo**, não na placa-mãe.
- [ ] Nos jogos: **NVIDIA Reflex** ou **AMD Anti-Lag** ligado e um **limite de FPS** um pouco abaixo da taxa do monitor.
- [ ] **OBS:** encoder da GPU (**NVENC** ou **AMF**) e OBS rodando como Administrador, para o Windows dar prioridade à gravação.

---

## Estrutura

```
SXTh3us-Tweaks.ps1          painel (UTF-8 sem BOM, exigido pelo irm | iex)
SXTh3us-Tweaks.cmd          abre o painel com dois cliques
autounattend/
└── autounattend.xml        instalação automática do Windows 11
docs/preview.png            print da interface
README.md
LICENSE
```

Arquivos que o painel cria no PC: `%ProgramData%\SXTh3us` (logs e desfazer), `%APPDATA%\SXTh3us\settings.json` (idioma, cor e opções escolhidas), `Imagens\SXTh3us` (wallpapers) e, se você pedir o atalho, `C:\Program Files\SXTh3us`.

## Licença e avisos

Código sob a licença [MIT](LICENSE).

Projeto independente, sem afiliação com Microsoft, NVIDIA, AMD, Valve, Epic Games, Electronic Arts, Ubisoft, Discord, Brave, Mozilla, Google ou com os autores dos programas da aba Apps. Os nomes e marcas citados pertencem aos seus donos e aparecem só para identificar os produtos. Nenhum programa de terceiros é distribuído aqui: o winget baixa cada um da fonte oficial, e cada programa segue a própria licença.
