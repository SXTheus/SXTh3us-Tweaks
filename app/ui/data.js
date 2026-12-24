'use strict';
// Textos e listas da interface. Cada par e [portugues, ingles].

const ICONS = {
  home: '<path d="M4 11 12 4l8 7v8a1 1 0 0 1-1 1h-4v-6H9v6H5a1 1 0 0 1-1-1z"/>',
  tweaks: '<path d="M4 8h9M19 8h1M4 16h1M11 16h9"/><circle cx="16" cy="8" r="2.600"/><circle cx="8" cy="16" r="2.600"/>',
  apps: '<rect x="4" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="13.500" y="4" width="6.500" height="6.500" rx="1.500"/><rect x="4" y="13.500" width="6.500" height="6.500" rx="1.500"/><path d="M16.750 13.500v6.500M13.500 16.750H20"/>',
  clean: '<path d="M5 7h14M10 4h4M7 7l1 12a1 1 0 0 0 1 1h6a1 1 0 0 0 1-1l1-12M10.500 11v5M13.500 11v5"/>',
  health: '<path d="M3 12h4l2.500-6 4 12 2.500-6h5"/>',
  look: '<path d="M12 4a8 8 0 1 0 0 16c1.500 0 2-1 1.600-2.100-.6-1.500.2-2.900 1.900-2.900H18a2 2 0 0 0 2-2c0-5-3.600-9-8-9z"/><path d="M8 11h.01M11 8h.01M15 9h.01"/>',
  tools: '<path d="M14.500 6.500a4 4 0 0 1 5-2l-2.500 2.500.5 2 2 .5L22 7a4 4 0 0 1-5.500 5L9 19.500A2.100 2.100 0 0 1 6 16.500L13.500 9a4 4 0 0 1 1-2.500z" transform="translate(-1.500)"/>',
  history: '<path d="M4 12a8 8 0 1 0 2.500-5.800L4 8.500M4 4v4.500h4.500M12 8v4.500l3 1.700"/>',
  about: '<circle cx="12" cy="12" r="8.500"/><path d="M12 11.200v5M12 7.800h.01"/>',
  settings: '<circle cx="12" cy="12" r="3"/><path d="M12 3v3M12 18v3M3 12h3M18 12h3M5.600 5.600l2.200 2.200M16.200 16.200l2.200 2.200M18.400 5.600l-2.200 2.200M7.800 16.200l-2.200 2.200"/>',
};

const PAGES = {
  home: ['Início', 'Home'],
  tweaks: ['Ajustes', 'Tweaks'],
  apps: ['Aplicativos', 'Apps'],
  clean: ['Limpeza', 'Cleanup'],
  health: ['Saúde do PC', 'PC health'],
  look: ['Aparência', 'Appearance'],
  tools: ['Ferramentas', 'Tools'],
  history: ['Histórico', 'History'],
  settings: ['Configurações', 'Settings'],
  about: ['Sobre', 'About'],
};

// tres niveis: cada um inclui tudo dos anteriores, e aqui fica so o que ele acrescenta
const PROFILES = {
  safe: {
    name: ['Seguro', 'Safe'],
    icon: '<path d="M12 3 5 6v5.500c0 4.300 2.900 7.800 7 9.500 4.100-1.700 7-5.200 7-9.500V6z"/><path d="m9 12 2.200 2.200L15.200 10"/>',
    who: ['Para mexer o mínimo', 'For the lightest touch'],
    what: ['Tira telemetria e anúncios e dá prioridade ao jogo. Nada do que você usa muda.', 'Removes telemetry and ads and gives games priority. Nothing you use changes.'],
    items: ['GameMode', 'WindowedGames', 'ForegroundBoost', 'Ads', 'DeliveryOpt', 'Telemetry', 'TelemetryTasks', 'SvcTelemetry', 'EdgeTelemetry', 'ChromeTelemetry', 'BraveTelemetry', 'FirefoxTelemetry', 'OfficeTelemetry', 'DevTelemetry', 'NvidiaTelemetry'],
  },
  balanced: {
    name: ['Equilibrado', 'Balanced'],
    icon: ICONS.tweaks,
    who: ['Para jogar com conforto', 'For comfortable gaming'],
    what: ['O máximo de desempenho em jogos, sem mexer na aparência do Windows.', 'Top gaming performance without touching how Windows looks.'],
    items: ['PowerPlan', 'PowerThrottling', 'Hags', 'Pagefile', 'SysMain', 'MemCompression', 'BackgroundApps', 'ErrorReporting', 'UsbHidPower', 'NicPower', 'WifiPower', 'GameBarOff', 'MouseAccel', 'StickyKeys', 'WindowsUx', 'EndTask', 'AiOff', 'Widgets', 'WebSearchOff', 'EdgeLite', 'BraveLite'],
  },
  ultra: {
    name: ['Ultra', 'Ultra'],
    icon: '<path d="M13 2 4 14h7l-1 8 10-12h-7z"/>',
    who: ['Para tirar tudo do PC', 'For squeezing out everything'],
    what: ['Tudo do Equilibrado, e ainda desliga animações, notificações e a indexação da pesquisa.', 'Everything in Balanced, and also turns off animations, notifications and search indexing.'],
    items: ['VisualFx', 'SearchIndexOff', 'NotificationsOff', 'Privacy', 'StartClean', 'StartNoRecommended', 'TaskbarClean', 'QuickAccessClean'],
  },
};

const CATEGORIES = [
  { id: 'perf', name: ['Desempenho', 'Performance'], items: ['PowerPlan', 'ForegroundBoost', 'PowerThrottling', 'Hags', 'Pagefile', 'SysMain', 'MemCompression', 'OptimizeDrive', 'BackgroundApps', 'SearchIndexOff', 'VisualFx', 'ErrorReporting', 'EdgeLite', 'BraveLite'] },
  { id: 'games', name: ['Jogos e mouse', 'Games and mouse'], items: ['GameMode', 'GameBarOff', 'WindowedGames', 'MouseAccel', 'StickyKeys', 'UsbHidPower'] },
  { id: 'clutter', name: ['Anúncios e IA', 'Ads and AI'], items: ['Ads', 'AiOff', 'Widgets', 'WebSearchOff'] },
  { id: 'privacy', name: ['Privacidade', 'Privacy'], items: ['Telemetry', 'TelemetryTasks', 'SvcTelemetry', 'Privacy', 'EdgeTelemetry', 'ChromeTelemetry', 'BraveTelemetry', 'FirefoxTelemetry', 'OfficeTelemetry', 'DevTelemetry', 'NvidiaTelemetry'] },
  { id: 'shell', name: ['Iniciar e Explorador', 'Start and Explorer'], items: ['StartClean', 'StartNoRecommended', 'TaskbarClean', 'TaskbarLeft', 'EndTask', 'WindowsUx', 'ExplorerThisPC', 'QuickAccessClean', 'FileExt', 'HiddenFiles', 'ClassicMenu', 'NotificationsOff'] },
  { id: 'net', name: ['Rede e atualizações', 'Network and updates'], items: ['NicPower', 'WifiPower', 'DeliveryOpt', 'WuDrivers', 'WuManual'] },
  { id: 'security', name: ['Segurança', 'Security'], items: ['Vbs'] },
];

// so entra se o PC atender
const NEEDS = {
  MemCompression: { ok: (h) => h.ram_gb >= 16, why: ['Bloqueado neste PC: com menos de 16 GB de RAM, trava mais.', 'Blocked on this PC: with less than 16 GB of RAM it stutters more.'] },
  SysMain: { ok: (h) => h.disk === 'nvme' || h.disk === 'ssd', why: ['Bloqueado neste PC: sem SSD, os programas abririam mais devagar.', 'Blocked on this PC: without an SSD, programs would open slower.'] },
};

const APP_CATS = {
  games: ['Jogos e conversa', 'Games and chat'],
  browser: ['Navegadores', 'Browsers'],
  media: ['Vídeo e gravação', 'Video and recording'],
  utils: ['Utilitários', 'Utilities'],
  monitor: ['Monitorar e ajustar', 'Monitoring and tuning'],
  driver: ['Placa de vídeo', 'Graphics card'],
  libs: ['Bibliotecas para jogos', 'Game libraries'],
};
const REMOVE_GROUPS = { ms: ['Microsoft', 'Microsoft'], xbox: ['Xbox', 'Xbox'], third: ['Outros programas', 'Other programs'] };
const CLEAN_GROUPS = { win: ['Windows', 'Windows'], browser: ['Navegadores', 'Browsers'] };

// saude: titulo, explicacao e o que o botao faz (fix = corrigir, tweak = ajuste, open = tela do Windows, page = tela do app)
const HEALTH = {
  FirewallOff: { t: ['Firewall desligado', 'Firewall is off'], d: ['O PC está sem essa proteção de rede.', 'The PC is missing this network protection.'], act: 'fix' },
  FirewallOn: { t: ['Firewall ligado', 'Firewall is on'] },
  DefenderPolicy: { t: ['Defender desligado por uma regra', 'Defender is turned off by a policy'], d: ['Algum programa desligou o antivírus do Windows pelo registro.', 'Some program turned off Windows antivirus through the registry.'], act: 'fix' },
  UacOff: { t: ['Aviso de administrador desligado', 'Administrator prompt is off'], d: ['Qualquer programa pode mudar o Windows sem perguntar.', 'Any program can change Windows without asking.'], act: 'fix' },
  UacSilent: { t: ['Windows não pergunta antes de dar permissão de administrador', 'Windows grants administrator access without asking'], d: ['O normal é perguntar.', 'Asking is the default.'], act: 'fix' },
  UacOn: { t: ['Aviso de administrador ligado', 'Administrator prompt is on'] },
  SecureBoot: { t: ['Secure Boot desligado', 'Secure Boot is off'], d: ['Alguns jogos online exigem. Liga na BIOS da placa-mãe.', 'Some online games require it. Turn it on in the motherboard BIOS.'] },
  Spectre: { t: ['Proteções do processador desligadas', 'Processor protections are off'], d: ['O ganho é mínimo em processadores atuais e o risco é real.', 'The gain is minimal on current processors and the risk is real.'], act: 'fix' },
  ServicesOk: { t: ['Serviços importantes em ordem', 'Important services are fine'] },
  Services: { t: ['Serviços importantes desativados', 'Important services are disabled'], d: ['Pode quebrar atualizações, Loja, Xbox, som ou rede: {0}.', 'May break updates, Store, Xbox, sound or network: {0}.'], act: 'fix' },
  WuPolicy: { t: ['Windows Update bloqueado', 'Windows Update is blocked'], d: ['O PC não recebe correções de segurança. Se ele é da empresa, não mude.', 'The PC gets no security fixes. If it belongs to a company, leave it.'], act: 'fix' },
  WuOff: { t: ['Atualizações automáticas desligadas', 'Automatic updates are off'], d: ['Melhor usar o ajuste "Windows Update manual": ele avisa e você instala quando quiser.', 'The "Manual Windows Update" tweak is better: it notifies and you install when you want.'], act: 'fix' },
  StorePolicy: { t: ['Microsoft Store bloqueada', 'Microsoft Store is blocked'], d: ['Também atrapalha o Xbox e a instalação de programas.', 'It also affects Xbox and app installs.'], act: 'fix' },
  Hosts: { t: ['Arquivo hosts bloqueia serviços da Microsoft', 'Hosts file blocks Microsoft services'], d: ['{0} linhas. Pode impedir atualizações, Loja e login no Xbox.', '{0} lines. May stop updates, Store and Xbox sign-in.'] },
  RebootPending: { t: ['O Windows está esperando reiniciar', 'Windows is waiting for a restart'], d: ['Uma atualização ou instalação termina quando o PC reiniciar.', 'An update or install finishes when the PC restarts.'] },
  Uptime: { t: ['Ligado há {0} dias', 'On for {0} days'], d: ['Reiniciar de vez em quando aplica atualizações e libera memória.', 'Restarting now and then applies updates and frees memory.'] },
  Startup: { t: ['{0} programas abrem com o Windows', '{0} programs start with Windows'], d: ['Desligue os que você não usa sempre.', 'Turn off the ones you do not always use.'], act: 'open', to: 'startup' },
  PagefileOff: { t: ['Memória virtual desligada', 'Virtual memory is off'], d: ['Jogos pesados podem fechar sem aviso.', 'Heavy games may close without warning.'], act: 'tweak', to: 'Pagefile' },
  PagefileSmall: { t: ['Memória virtual muito pequena', 'Virtual memory is too small'], d: ['Menos de 4 GB: jogos pesados podem fechar.', 'Less than 4 GB: heavy games may close.'], act: 'tweak', to: 'Pagefile' },
  PagefileOk: { t: ['Memória virtual ligada', 'Virtual memory is on'] },
  ServerCache: { t: ['Memória configurada para servidor', 'Memory is set up for a server'], d: ['Tira memória dos jogos.', 'Takes memory away from games.'], act: 'fix' },
  SlowShutdown: { t: ['Desligamento lento', 'Slow shutdown'], d: ['O Windows apaga a memória virtual toda vez que desliga.', 'Windows wipes virtual memory on every shutdown.'], act: 'fix' },
  InputQueue: { t: ['Fila do mouse ou teclado curta demais', 'Mouse or keyboard queue is too short'], d: ['Pode perder cliques e teclas rápidas.', 'May drop fast clicks and keys.'], act: 'fix' },
  GpuRecovery: { t: ['Recuperação da placa de vídeo desligada', 'Graphics card recovery is off'], d: ['Se o driver travar, o PC congela em vez de se recuperar.', 'If the driver hangs, the PC freezes instead of recovering.'], act: 'fix' },
  GameModeOff: { t: ['Modo de Jogo desligado', 'Game Mode is off'], act: 'tweak', to: 'GameMode' },
  PowerSaver: { t: ['Economia de energia ligada', 'Power saver is on'], d: ['Segura o processador e a placa de vídeo nos jogos.', 'Holds back the processor and graphics card in games.'], act: 'tweak', to: 'PowerPlan' },
  CpuCapped: { t: ['Processador limitado a {0}%', 'Processor capped at {0}%'], d: ['O plano de energia não deixa ele usar tudo.', 'The power plan does not let it run at full speed.'], act: 'fix' },
  SpaceLow: { t: ['Pouco espaço: {0} GB livres de {1} GB', 'Low space: {0} GB free of {1} GB'], act: 'page', to: 'clean' },
  SpaceOk: { t: ['{0} GB livres de {1} GB', '{0} GB free of {1} GB'] },
  TrimOff: { t: ['TRIM desligado', 'TRIM is off'], d: ['O SSD fica mais lento com o tempo.', 'The SSD gets slower over time.'], act: 'fix' },
  Monitor: { t: ['Monitor a {0} Hz, mas aceita {1} Hz', 'Monitor at {0} Hz, but supports {1} Hz'], d: ['Mude em Tela avançada, nas Configurações do Windows.', 'Change it in Advanced display, in Windows Settings.'], act: 'open', to: 'display' },
  NoAntivirus: { t: ['Nenhum antivírus ativo', 'No active antivirus'], d: ['Ligue a Proteção em tempo real na Segurança do Windows.', 'Turn on Real-time protection in Windows Security.'], act: 'open', to: 'antivirus' },
  Antivirus: { t: ['Antivírus ativo: {0}', 'Active antivirus: {0}'] },
  DiskBad: { t: ['Disco com problema: {0}', 'Drive problem: {0}'], d: ['Copie seus arquivos importantes para outro lugar o quanto antes.', 'Copy your important files somewhere else as soon as you can.'] },
  OneStick: { t: ['Um pente de memória só', 'Only one memory stick'], d: ['Dois pentes iguais rendem mais em muitos jogos.', 'Two matching sticks perform better in many games.'] },
  RamSlow: { t: ['Memória na velocidade básica ({0} MT/s)', 'Memory at base speed ({0} MT/s)'], d: ['Se a sua memória for mais rápida que isso, ligue o XMP ou EXPO na BIOS.', 'If your memory is rated faster, turn on XMP or EXPO in the BIOS.'] },
  NoGpuDriver: { t: ['Driver da placa de vídeo não instalado', 'Graphics driver is not installed'], d: ['Instale o driver do fabricante: NVIDIA, AMD ou Intel.', 'Install the driver from the maker: NVIDIA, AMD or Intel.'], act: 'page', to: 'apps' },
  OldGpuDriver: { t: ['Driver de vídeo com mais de 6 meses', 'Graphics driver is over 6 months old'], d: ['{0}. Só vale atualizar se algo não estiver indo bem ou para um jogo novo.', '{0}. Update only if something is not working well or for a new game.'] },
};

const TOOLS = {
  repair: { ids: ['RepairImage', 'RepairFiles'], t: ['Reparar o Windows', 'Repair Windows'], d: ['Confere os arquivos do sistema e conserta os que estiverem com defeito. Precisa de internet e pode levar meia hora.', 'Checks system files and fixes damaged ones. Needs internet and may take half an hour.'], b: ['Reparar', 'Repair'] },
  point: { ids: ['RestorePoint'], t: ['Criar ponto de restauração', 'Create a restore point'], d: ['Guarda o estado do Windows para você voltar se algo der errado.', 'Saves the state of Windows so you can go back if something goes wrong.'], b: ['Criar', 'Create'] },
  explorer: { t: ['Reiniciar o Explorador', 'Restart Explorer'], d: ['Resolve barra de tarefas travada. A tela pisca e as pastas abertas fecham.', 'Fixes a stuck taskbar. The screen flickers and open folders close.'], b: ['Reiniciar', 'Restart'] },
  update: { t: ['Windows Update', 'Windows Update'], d: ['Abre a tela de atualizações do Windows.', 'Opens the Windows updates screen.'], b: ['Abrir', 'Open'] },
};
const EXTRA_NAMES = {
  AutoLogonOff: ['Pedir senha ao entrar', 'Ask for password at sign-in'],
  restore: ['Ponto de restauração', 'Restore point'],
  RestorePoint: ['Ponto de restauração', 'Restore point'],
  RepairImage: ['Reparo da imagem do Windows', 'Windows image repair'],
  RepairFiles: ['Reparo dos arquivos do sistema', 'System files repair'],
  Dns: ['DNS', 'DNS'],
  DnsAuto: ['DNS automático', 'Automatic DNS'],
  DnsCloudflare: ['DNS da Cloudflare', 'Cloudflare DNS'], DnsGoogle: ['DNS do Google', 'Google DNS'], DnsQuad9: ['DNS da Quad9', 'Quad9 DNS'], DnsOpenDNS: ['DNS da OpenDNS', 'OpenDNS'],
  OneDrive: ['OneDrive', 'OneDrive'],
};

const SWATCHES = [
  ['#2468ff', ['Azul', 'Blue']], ['#00c8f0', ['Ciano', 'Cyan']], ['#10d868', ['Verde', 'Green']], ['#ffc800', ['Amarelo', 'Yellow']],
  ['#ff7414', ['Laranja', 'Orange']], ['#ff3350', ['Vermelho', 'Red']], ['#ff3ccf', ['Rosa', 'Pink']], ['#8a45ff', ['Violeta', 'Violet']],
];
const WALLS = { Rings: ['Anéis', 'Rings'], Waves: ['Ondas', 'Waves'], Hex: ['Hexágonos', 'Hexagons'], Aurora: ['Aurora', 'Aurora'], Minimal: ['Mínimo', 'Minimal'] };

const TX = {
  build: ['v{0}', 'v{0}'], buildDev: ['v{0}, em teste', 'v{0}, testing'],
  min: ['Minimizar', 'Minimize'], max: ['Maximizar', 'Maximize'], close: ['Fechar', 'Close'],
  reading: ['Lendo…', 'Reading…'], unknown: ['Não identificado', 'Not identified'],
  cancel: ['Cancelar', 'Cancel'], done: ['Concluir', 'Done'], undo: ['Desfazer', 'Undo'], open: ['Abrir', 'Open'], retry: ['Tentar de novo', 'Try again'],
  failLoad: ['Não deu para ler isto agora.', 'Could not read this right now.'],

  homeTitle: ['Que PC é o seu?', 'What PC do you have?'],
  cpu: ['Processador', 'Processor'], gpu: ['Placa de vídeo', 'Graphics card'], ram: ['Memória', 'Memory'], disk: ['Disco do Windows', 'Windows drive'],
  focus: ['Escolha o nível', 'Choose a level'],
  pick: ['Recomendado', 'Recommended'],
  now: ['Agora', 'Right now'],
  homeOn1: ['1 ajuste já está ativo neste PC.', '1 tweak is already active on this PC.'],
  homeOn: ['{0} ajustes já estão ativos neste PC.', '{0} tweaks are already active on this PC.'],
  homeTodo: ['O perfil {0} ainda muda {1}.', 'The {0} profile still changes {1}.'],
  homeAll: ['Tudo do perfil {0} já está ativo.', 'Everything in the {0} profile is already active.'],
  seeEach: ['Ver um por um', 'See each one'],
  homeDrift: ['Voltou ao que era depois de aplicado: {0}. Costuma ser atualização do Windows.', 'Went back after being applied: {0}. Usually a Windows update.'],
  homeReboot: ['Falta reiniciar para terminar o que foi aplicado.', 'A restart is needed to finish what was applied.'],
  homeUndo: ['Última mudança em {0}.', 'Last change on {0}.'], seeHistory: ['Ver histórico', 'See history'],
  thing1: ['{0} coisa', '{0} thing'], thingN: ['{0} coisas', '{0} things'],

  tweaksHint: ['Marque o que quer ligado. Nada muda até você revisar e aplicar.', 'Check what you want on. Nothing changes until you review and apply.'],
  search: ['Procurar ajuste', 'Search tweaks'],
  chipProfile: ['Do perfil {0}', '{0} profile'], chipAll: ['Todos', 'All'],
  nothing: ['Nenhum ajuste com “{0}”.', 'No tweak matches “{0}”.'],
  stOn: ['Ativo', 'Active'], stOff: ['Desligado', 'Off'], stNa: ['Não se aplica aqui', 'Does not apply here'], stApply: ['Vai ligar', 'Will turn on'], stUndo: ['Vai desligar', 'Will turn off'],
  stWait: ['Vale ao reiniciar', 'After restart'], stDrift: ['Voltou ao que era', 'Went back'], stOnce: ['Roda uma vez', 'Runs once'], stBlocked: ['Bloqueado', 'Blocked'],
  more: ['Detalhes de {0}', 'Details of {0}'],
  risk1: ['Risco baixo', 'Low risk'], risk2: ['Risco médio', 'Medium risk'], risk3: ['Risco alto', 'High risk'],
  reboot: ['Precisa reiniciar', 'Needs a restart'],
  naWhy: ['O programa ou a peça que este ajuste muda não existe neste PC.', 'The program or part this tweak changes does not exist on this PC.'],
  before: ['Já estava assim antes do app, então ele deixa como está.', 'It was already like this before the app, so it is left alone.'],
  canUndo: ['Desmarque para voltar ao que era antes.', 'Uncheck to go back to how it was.'], canReset: ['Desmarque para voltar ao padrão do Windows.', 'Uncheck to go back to the Windows default.'], ofOther: ['É do perfil {0}', 'Belongs to the {0} profile'], offOf: ['Desligado: {0}', 'Turned off: {0}'], homeOff: ['{0} ajustes ligados não são deste perfil e vão desligar.', '{0} active tweaks are not in this profile and will turn off.'], homeOff1: ['{0} ajuste ligado não é deste perfil e vai desligar.', '{0} active tweak is not in this profile and will turn off.'],

  sumChange1: ['mudança', 'change'], sumChangeN: ['mudanças', 'changes'],
  sumReboot1: ['{0} pede reinício', '{0} needs a restart'], sumRebootN: ['{0} pedem reinício', '{0} need a restart'],
  sumRisk: ['{0} de risco médio ou alto', '{0} with medium or high risk'],
  review: ['Revisar', 'Review'],
  reviewTitle: ['Revisar antes de aplicar', 'Review before applying'],
  willOn: ['Vai ligar', 'Will turn on'], willUndo: ['Vai desligar', 'Will turn off'],
  point: ['Criar ponto de restauração antes', 'Create a restore point first'],
  pointHint: ['Leva até um minuto. É uma segurança a mais: o app já guarda o valor antigo de cada ajuste.', 'Takes up to a minute. It is extra safety: the app already saves the old value of each tweak.'],
  admin: ['O Windows vai pedir permissão de administrador.', 'Windows will ask for administrator permission.'],
  apply1: ['Aplicar 1 mudança', 'Apply 1 change'], applyN: ['Aplicar {0} mudanças', 'Apply {0} changes'],

  runApply: ['Aplicando', 'Applying'], runUndo: ['Desfazendo', 'Undoing'], runClean: ['Limpando', 'Cleaning'], runInstall: ['Instalando', 'Installing'], runRemove: ['Removendo', 'Removing'], runFix: ['Corrigindo', 'Fixing'], runTool: ['Trabalhando', 'Working'],
  waitAdmin: ['Aceite o pedido de administrador do Windows.', 'Accept the Windows administrator request.'],
  progress: ['{0} de {1}', '{0} of {1}'],
  keepOpen: ['Pode usar o PC normalmente. Só não desligue.', 'You can keep using the PC. Just do not turn it off.'],
  cancelled: ['Cancelado', 'Cancelled'], cancelledHint: ['O pedido de administrador não foi aceito. Nada mudou.', 'The administrator request was not accepted. Nothing changed.'],
  ended: ['Pronto', 'Done'], endedBad: ['Terminou, com avisos', 'Finished with warnings'], failed: ['Não terminou', 'Did not finish'],
  freed: ['{0} liberados', '{0} freed'],
  rOk: ['Feito', 'Done'], rAlready: ['Já estava', 'Already there'], rNa: ['Não se aplica', 'Not applicable'], rPartial: ['Em parte', 'Partly'], rUndone: ['Desfeito', 'Undone'], rOff: ['Desligado', 'Turned off'], rError: ['Não deu', 'Failed'],
  openBrowser: ['{0} está aberto. Feche e limpe de novo.', '{0} is open. Close it and clean again.'],
  partialWhy: ['O Windows protege uma parte e não deixou mudar.', 'Windows protects part of it and did not allow the change.'],
  rebootAsk: ['Reinicie o PC para terminar.', 'Restart the PC to finish.'], rebootNow: ['Reiniciar agora', 'Restart now'], later: ['Depois', 'Later'],

  tabInstall: ['Instalar', 'Install'], tabRemove: ['Remover', 'Remove'],
  installHint: ['Marque os programas e instale todos de uma vez. Vêm do winget, o instalador oficial da Microsoft.', 'Pick programs and install them all at once. They come from winget, the official Microsoft installer.'],
  installed: ['Instalado', 'Installed'], part: ['Instalado em parte', 'Partly installed'], page: ['Abrir site oficial', 'Open official site'],
  bInstall1: ['Instalar 1 programa', 'Install 1 program'], bInstallN: ['Instalar {0} programas', 'Install {0} programs'],
  removeHint: ['Só aparece o que está neste PC. Remover não tem Desfazer: para voltar, instale de novo pela Microsoft Store.', 'Only what is on this PC is listed. Removing has no Undo: to get it back, reinstall from the Microsoft Store.'],
  removeNone: ['Nenhum app de fábrica para remover. Este Windows já está limpo.', 'No built-in apps to remove. This Windows is already clean.'],
  pickRec: ['Marcar recomendados ({0})', 'Check recommended ({0})'],
  bRemove1: ['Remover 1 app', 'Remove 1 app'], bRemoveN: ['Remover {0} apps', 'Remove {0} apps'],
  removeAsk: ['Remover estes apps?', 'Remove these apps?'],
  picked1: ['selecionado', 'selected'], pickedN: ['selecionados', 'selected'],
  oneDriveHint: ['Seus arquivos ficam na pasta. Só o programa sai.', 'Your files stay in the folder. Only the program goes.'],

  cleanHint: ['O que já vem marcado é seguro: o Windows recria sozinho. Senhas e favoritos nunca são apagados.', 'What is already checked is safe: Windows rebuilds it. Passwords and bookmarks are never deleted.'],
  sizeLater: ['Só dá para saber limpando', 'Known after cleaning'], sizeZero: ['Vazio', 'Empty'],
  bClean: ['Limpar', 'Clean'], bCleanSize: ['Limpar {0}', 'Clean {0}'], cleanSum: ['{0} para liberar', '{0} to free'],
  cleanAsk: ['Apagar isto de vez?', 'Delete this for good?'], cleanAskHint: ['Estes itens não voltam depois:', 'These items do not come back:'],
  again: ['Medir de novo', 'Measure again'],

  healthHint: ['O app só olha. Nada muda sem você clicar.', 'The app only looks. Nothing changes unless you click.'],
  healthOk: ['Nenhum problema encontrado', 'No problems found'], healthN: ['{0} para ver', '{0} to look at'],
  fix: ['Corrigir', 'Fix'], check: ['Verificar de novo', 'Check again'], fine: ['Em ordem', 'All good'], sevBad: ['Importante', 'Important'], sevWarn: ['Atenção', 'Warning'], sevInfo: ['Bom saber', 'Good to know'],
  seeTweak: ['Ver ajuste', 'See tweak'],

  lookTitle: ['Aparência do Windows', 'Windows appearance'],
  lookHint: ['Muda o Windows inteiro. Para mudar só este programa, vá em Configurações.', 'Changes all of Windows. To change only this program, go to Settings.'],
  mode: ['Tema do Windows', 'Windows theme'], dark: ['Escuro', 'Dark'], light: ['Claro', 'Light'],
  transp: ['Transparência', 'Transparency'], transpHint: ['Efeito de vidro na barra de tarefas e no Iniciar.', 'Glass effect on the taskbar and Start.'],
  winColor: ['Cor do Windows', 'Windows color'], custom: ['Outra cor', 'Other color'],
  colorBar: ['Usar na barra de tarefas e no Iniciar', 'Use on the taskbar and Start'], colorBarHint: ['Só aparece com o tema escuro.', 'Only shows with the dark theme.'],
  colorTitle: ['Usar nas bordas das janelas', 'Use on window borders'], useColor: ['Usar esta cor', 'Use this color'],
  wall: ['Papel de parede', 'Wallpaper'], wallHint: ['Desenhado na hora, na cor escolhida acima e no tamanho da sua tela.', 'Drawn on the spot, in the color chosen above and at your screen size.'], useWall: ['Usar este', 'Use this one'], drawing: ['Desenhando…', 'Drawing…'],
  lookUndo: ['Voltar ao que era antes', 'Back to how it was'], lookDone: ['Pronto. Se a barra não mudar, reinicie o Explorador em Ferramentas.', 'Done. If the taskbar does not change, restart Explorer in Tools.'], lookUndone: ['Aparência de volta ao que era.', 'Appearance is back to how it was.'],

  dns: ['DNS mais rápido', 'Fastest DNS'], dnsHint: ['O DNS encontra o endereço dos sites. Ajuda a abrir páginas, mas não muda o ping dos jogos.', 'DNS finds website addresses. It helps pages open, but does not change ping in games.'],
  dnsTest: ['Testar', 'Test'], dnsTesting: ['Testando…', 'Testing…'], dnsUse: ['Usar', 'Use'], dnsNow: ['Em uso', 'In use'], dnsNone: ['Sem resposta', 'No answer'], dnsAuto: ['Voltar ao automático', 'Back to automatic'], dnsMine: ['Atual ({0})', 'Current ({0})'],
  dnsKeep: ['O seu DNS atual já é o mais rápido. Não precisa mudar.', 'Your current DNS is already the fastest. No need to change.'],

  historyHint: ['Tudo que o app mudou e ainda dá para desfazer. Cada item volta ao valor que tinha antes.', 'Everything the app changed that can still be undone. Each item goes back to its previous value.'],
  historyNone: ['Nada para desfazer. Quando você aplicar algo, aparece aqui.', 'Nothing to undo. When you apply something, it shows up here.'],
  undoAll: ['Desfazer tudo', 'Undo everything'], undoAsk: ['Desfazer tudo?', 'Undo everything?'], undoAskHint: ['{0} itens voltam ao que eram antes do app.', '{0} items go back to how they were before the app.'],
  historyNot: ['Não voltam por aqui: apps removidos, programas instalados e arquivos apagados na limpeza. O que você mudou em Aparência volta pela própria tela.', 'Not undone here: removed apps, installed programs and files deleted in cleanup. Changes made in Appearance are undone on that screen.'],
  fixOf: ['Correção: {0}', 'Fix: {0}'],

  settingsHint: ['Muda só este programa. Para mudar o Windows, vá em Aparência.', 'Changes only this program. To change Windows, go to Appearance.'],
  sTheme: ['Tema', 'Theme'], sSystem: ['Igual ao Windows', 'Same as Windows'], sColor: ['Cor', 'Color'], sWinColor: ['Cor do Windows', 'Windows color'],
  sColorFixed: ['O tom foi ajustado um pouco para o texto continuar legível.', 'The shade was adjusted slightly so text stays readable.'],
  sDensity: ['Espaçamento', 'Spacing'], sCozy: ['Confortável', 'Comfortable'], sCompact: ['Compacto', 'Compact'],
  sScale: ['Tamanho do texto', 'Text size'], sMotion: ['Animações', 'Animations'], sReduced: ['Reduzidas', 'Reduced'], sStart: ['Abrir em', 'Open on'], sLast: ['Última tela', 'Last screen'],
  sReset: ['Restaurar padrão', 'Restore defaults'],

  aboutWhat: ['Deixa o Windows 11 leve, rápido e do seu jeito, e guarda o que mudou para você poder voltar.', 'Makes Windows 11 light, fast and yours, and saves what it changed so you can go back.'],
  aboutBy: ['Criado por', 'Created by'], aboutVersion: ['Versão {0}', 'Version {0}'],
  github: ['Ver no GitHub', 'View on GitHub'], report: ['Relatar um problema', 'Report a problem'], news: ['Novidades', 'What’s new'],
  upTitle: ['Atualizações', 'Updates'],
  upIdle: ['Ainda não verificado', 'Not checked yet'], upBusy: ['Verificando…', 'Checking…'], upOk: ['Você está na versão mais recente', 'You are on the latest version'], upNew: ['Versão {0} disponível', 'Version {0} available'], upFail: ['Não deu para verificar', 'Could not check'],
  upAt: ['Verificado às {0}', 'Checked at {0}'], upCheck: ['Verificar atualizações', 'Check for updates'], upNow: ['Atualizar agora', 'Update now'],
  upAuto: ['Verificar ao abrir', 'Check on open'], upAutoHint: ['Só avisa. Nada é instalado sem você clicar.', 'It only tells you. Nothing is installed unless you click.'],
  upRun: ['Atualizando para a versão {0}', 'Updating to version {0}'], upRunHint: ['O app fecha e abre sozinho na versão nova.', 'The app closes and reopens by itself on the new version.'], upBad: ['Não deu para atualizar', 'Could not update'], upBadHint: ['Você continua na versão atual. Se preferir, baixe pelo GitHub.', 'You are still on the current version. You can also download it from GitHub.'], upPage: ['Baixar pelo GitHub', 'Download from GitHub'],
  infoTitle: ['Informações', 'Information'],
  license: ['Licença', 'License'], licenseHint: ['MIT, gratuito e de código aberto.', 'MIT, free and open source.'], read: ['Ler', 'Read'],
  wTitle: ['O Windows está pronto', 'Windows is ready'],
  wText: ['Escolha um nível aqui embaixo e instale seus programas em Aplicativos. Sua conta ainda está sem senha.', 'Choose a level below and install your programs in Apps. Your account still has no password.'],
  wText2: ['Escolha um nível aqui embaixo e instale seus programas em Aplicativos.', 'Choose a level below and install your programs in Apps.'],
  pwTitle: ['Senha do Windows', 'Windows password'], pwSet: ['Colocar senha', 'Set a password'],
  pwAuto: ['Este PC entra direto, sem pedir senha.', 'This PC signs in directly, without asking for a password.'], pwHint: ['Abre a tela do Windows onde você cria ou troca a senha.', 'Opens the Windows screen where you create or change the password.'],
  pwAsk: ['O PC para de entrar sozinho, e em seguida abre a tela do Windows onde você cria a senha. O app nunca vê o que você digita.', 'The PC stops signing in by itself, and then the Windows screen where you create the password opens. The app never sees what you type.'],
  nameTitle: ['Nome da conta', 'Account name'], nameHint: ['Abre a tela do Windows onde você muda o nome que aparece ao entrar.', 'Opens the Windows screen where you change the name shown at sign-in.'],
  runPw: ['Preparando', 'Preparing'], hide: ['Dispensar', 'Dismiss'],
  privacy: ['Privacidade', 'Privacy'], indep: ['Projeto independente', 'Independent project'], indepHint: ['Sem ligação com a Microsoft nem com os donos dos programas citados.', 'Not affiliated with Microsoft or the owners of the programs mentioned.'],
  privacyHint: ['Não coleta dados e não tem conta. Só usa a internet para verificar atualizações, instalar programas, reparar o Windows e testar o DNS.', 'Collects no data and has no account. It only uses the internet to check for updates, install programs, repair Windows and test DNS.'],
};
