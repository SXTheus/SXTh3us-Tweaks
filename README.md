# SXTh3us Tweaks

[![Versão](https://img.shields.io/github/v/release/SXTheus/SXTh3us-Tweaks?label=vers%C3%A3o)](https://github.com/SXTheus/SXTh3us-Tweaks/releases/latest)
[![Downloads](https://img.shields.io/github/downloads/SXTheus/SXTh3us-Tweaks/total?label=downloads)](https://github.com/SXTheus/SXTh3us-Tweaks/releases)
[![Licença MIT](https://img.shields.io/badge/licen%C3%A7a-MIT-blue)](LICENSE)

Deixa o **Windows 11** leve, rápido e do seu jeito, e guarda o que mudou para você poder voltar. Um programa só, sem instalador, em português e inglês.

**[Conheça o site](https://sxtheus.github.io/SXTh3us-Tweaks/)**

*Makes Windows 11 light and fast, and saves what it changed so you can go back. Single file, no installer, in Portuguese and English.*

![Tela inicial, com os níveis Seguro, Equilibrado e Ultra](docs/inicio.png)

## Baixar

**[Baixar SXTh3us-Tweaks.exe](https://github.com/SXTheus/SXTh3us-Tweaks/releases/latest/download/SXTh3us-Tweaks.exe)** e abrir. Precisa do Windows 11 de 64 bits.

Ou pelo PowerShell, sem precisar de administrador. O comando confere a assinatura, cria o atalho no menu Iniciar e abre:

```powershell
irm https://raw.githubusercontent.com/SXTheus/SXTh3us-Tweaks/main/SXTh3us-Tweaks.ps1 | iex
```

Baixe só por esta página. O programa não tem assinatura paga, então o Windows pode mostrar **"O Windows protegeu o computador"** na primeira vez. Para conferir o arquivo antes de abrir, compare o SHA-256 com o que a página da versão mostra:

```powershell
Get-FileHash .\SXTh3us-Tweaks.exe
```

Se for o mesmo, é o arquivo publicado aqui: clique em **Mais informações > Executar assim mesmo**. Não precisa desligar o antivírus.

## Níveis

Cada nível inclui tudo do anterior. Antes de aplicar, o app mostra a lista do que vai ligar e desligar, e você desmarca o que não quiser.

| Nível | Para quem | O que faz |
|---|---|---|
| **Seguro** | Quer mexer o mínimo | Tira telemetria e anúncios e dá prioridade ao jogo |
| **Equilibrado** (recomendado) | Quer o máximo em jogos sem mexer na aparência | Energia no máximo, HAGS, memória virtual, apps em segundo plano, mouse sem aceleração, USB e rede sem economia de energia, sem Widgets e sem a IA do Windows, do Office e dos navegadores |
| **Ultra** | Quer tirar tudo do PC | Desliga também animações, notificações e a indexação da pesquisa, bloqueia localização e dados pessoais para apps e enxuga o Iniciar e a barra de tarefas |

O que não se aplica ao seu PC fica de fora, e o que seria ruim nele fica bloqueado. Desligar o isolamento de núcleo (VBS) reduz a proteção do Windows, então não entra em nenhum nível: só liga quem marcar.

## O que tem

- **Ajustes:** 57, com busca. Cada um mostra em símbolos o que melhora e o que custa, com o risco e, quando existe, a página oficial que explica.
- **Peças para jogos:** Visual C++, .NET, DirectX antigo e DirectPlay num botão só, direto da Microsoft.
- **Aplicativos:** instala vários de uma vez pelo winget (navegadores, Steam, Discord, OBS, 7-Zip e outros).
- **Desinstalar:** tira vários programas de uma vez, os seus, os da Loja e os de fábrica, e mostra as pastas que sobraram. O que você marcar vai para a Lixeira.
- **Inicialização:** liga e desliga o que abre junto com o Windows, sem apagar nada.
- **O Windows desfez:** avisa quando uma atualização volta algum ajuste e religa com um clique.
- **Limpeza:** mostra quanto cada item ocupa e quais arquivos saem, antes de apagar. Inclui o cache de programas como Discord e Steam.
- **Saúde do PC:** procura problemas e só corrige quando você clica.
- **Manutenção:** vê nos avisos do próprio Windows se vale a pena e, com um botão, faz tudo em ordem: DISM, SFC, CHKDSK, TRIM no SSD e cache de DNS. Mostra o andamento e o que foi consertado.
- **Aparência:** tema, cor e papéis de parede desenhados na hora.
- **Ferramentas:** DNS mais rápido, ponto de restauração, senha e nome da conta.
- **Suas escolhas:** salve num arquivo antes de formatar e abra depois. O app mostra o que muda antes de aplicar.

![Tela de ajustes, com o que cada um melhora e custa](docs/ajustes.png)

![Tela Aplicativos, com as peças para jogos](docs/aplicativos.png)

![Tela Manutenção, com o andamento de cada etapa](docs/manutencao.png)

## Como voltar atrás

Em **Histórico** dá para desfazer um item ou tudo: cada ajuste volta ao valor que tinha antes. Não voltam por ali os programas desinstalados, os instalados, os arquivos apagados na limpeza e o que a manutenção consertou.

## Atualizações

O app verifica ao abrir se há versão nova e avisa. Um clique baixa, confere a assinatura e reabre na versão nova. Nada é instalado sozinho, e dá para desligar a verificação em **Sobre**.

![Tela Sobre](docs/sobre.png)

## Privacidade e limites

- Não coleta dados e não tem conta. Só usa a internet para verificar atualizações, instalar programas e peças da Microsoft, reparar o Windows e testar o DNS.
- O arquivo de escolhas guarda só o nível, os ajustes, os programas da lista e o visual do app. Nada do seu PC ou da sua conta.
- Não desliga o Defender, o Firewall, o SmartScreen, o UAC nem o Windows Update.
- Não ativa o Windows e não distribui programas de terceiros: cada um é baixado da fonte oficial.

Para remover o app, desfaça o que quiser no Histórico e apague o `.exe`, a pasta `C:\Program Files\SXTh3us` e a pasta `%LOCALAPPDATA%\io.github.sxtheus.tweaks`.

## Instalação do Windows sem perguntas

O arquivo [`autounattend.xml`](autounattend/autounattend.xml) instala o Windows 11 em pt-BR já sem apps de fábrica e com telemetria mínima. No primeiro acesso, o SXTh3us Tweaks abre sozinho na versão mais nova, para você escolher o nível, instalar os programas e colocar uma senha.

1. Crie o pendrive com a [Ferramenta de Criação de Mídia](https://www.microsoft.com/pt-br/software-download/windows11).
2. Copie o `autounattend.xml` para a **raiz** do pendrive. No Rufus, desmarque as opções de personalização do Windows.
3. Se quiser, copie também o `SXTh3us-Tweaks.exe` para a raiz: ele abre mesmo sem internet, e é uma boa se o Windows não reconhecer a sua placa de rede. Sem ele, o programa é baixado assim que a internet funcionar, em até uma hora.

| Ponto | Como está |
|---|---|
| Disco | Você escolhe. Nada é formatado sozinho |
| Conta | Local, administrador, **sem senha**, com o nome `SXTh3us`. Troque em `<Username>`, `<Name>` e `<DisplayName>` |
| Chave | Genérica e pública do Windows 11 Pro: só escolhe a edição, **não ativa** |
| Segurança | O isolamento de núcleo (VBS) fica desligado. TPM, Secure Boot e RAM são verificados normalmente |
| Teclado | Português com layout Estados Unidos-Internacional. Para ABNT2, troque `0416:00020409` por `0416:00010416` |
| Drivers | O Windows Update não instala drivers. Tenha o de rede num pendrive |


## Compilar

Precisa do [Rust](https://rustup.rs) e das ferramentas de C++ do Visual Studio.

```powershell
cd app
cargo test
cargo build --release
```

## Ajuda

[Relate um problema ou mande uma ideia](https://github.com/SXTheus/SXTh3us-Tweaks/issues/new/choose). Falha de segurança: veja [SECURITY.md](SECURITY.md).

## Licença

Criado por **SXTh3us**, sob a licença [MIT](LICENSE). Use por sua conta e risco.

A versão 1, em PowerShell, continua na [página dela](https://github.com/SXTheus/SXTh3us-Tweaks/releases/tag/v1.0). Se você aplicou ajustes por ela, desfaça por ela.

Projeto independente, sem ligação com a Microsoft nem com os donos dos programas citados. Nomes e marcas pertencem aos seus donos e aparecem só para identificar os produtos.
