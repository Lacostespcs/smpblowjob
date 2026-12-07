# Minecraft SMP

Abra o repositório em um GitHub Codespace com pelo menos 4 GB de RAM. Na branch de trabalho, execute:

```bash
bash scripts/setup.sh
```

O script sobe o Crafty 4.11.1, confirma o Java 25 no contêiner e prepara o Paper 26.3 build 273 estável com Geyser, Floodgate e a Feira da Vila. As versões e hashes dos downloads estão em `scripts/versions.json`. Tudo que muda durante o uso fica em `/workspaces/smp-minecraft-data`. O repositório partiu sem mundo nem configurações de plugins. Depois da importação, o Crafty mantém a versão e os dados que já estiverem instalados.

## Primeiro acesso

1. Na aba **Ports** do Codespace, abra **8443 (Crafty HTTPS)** e confira que está **Private**. O setup também mostra a URL. Consulte a senha inicial na sessão privada com `cat /workspaces/smp-minecraft-data/crafty/config/default-creds.txt` e troque-a no painel.
2. O setup registra **Minecraft SMP (Codespaces)** pela API de importação do Crafty e configura o comando do Paper com Java 25 e autostart. No servidor, clique **Terminal → Start**, leia e aceite a [EULA do Minecraft](https://www.minecraft.net/eula). O setup deixa essa decisão para você.
3. Se a API falhar, confira primeiro se **Minecraft SMP (Codespaces)** já aparece. Se estiver ausente, baixe `/workspaces/smp-minecraft-data/import/smp.zip` pelo Explorer do Codespace. No painel use **Create a Server → Minecraft-Java → Upload Zip File For Server Import**, dê o nome **Minecraft SMP (Codespaces)**, selecione a raiz **SMP**, indique `paper.jar`, porta **25565**, 1 GB mínimo e 2 GB máximo. Depois, em **Config**, salve **Server Execution Command** como `/opt/smp/start-paper.sh -Xms1G -Xmx2G`, **Server Stop Command** como `stop` e habilite **Server Auto Start**.
4. Se quiser que o setup solicite Start/Restart depois de trocar a senha inicial, crie um token de API no perfil do Crafty com acesso e permissão de comandos para o SMP. Salve-o como `CRAFTY_API_TOKEN` em **Settings → Codespaces → Secrets** no GitHub. Para recuperar uma importação pendente pela API, o token também precisa ter permissão de criação e configuração.

[Importação no Crafty](https://docs.craftycontrol.com/pages/user-guide/server-creation/minecraft/) · [Configuração do servidor](https://docs.craftycontrol.com/pages/user-guide/server-config/minecraft/)

## Java e Bedrock pelo Playit

1. Abra o [assistente de vínculo do agente Docker](https://playit.gg/account/setup/wizard/new-account/docker/docker-name) que o setup mostra, crie o agente em sua conta e salve a chave como **`PLAYIT_SECRET_KEY`** em Codespaces Secrets. Reabra o Codespace para carregar os segredos e repita o setup.
2. No dashboard do Playit, em **Tunnels → New Tunnel**, selecione esse agente. Crie **Minecraft Java**, origem TCP `127.0.0.1:25565`, e **Minecraft Bedrock (NetherNet)**, origem UDP `127.0.0.1:19132`, com **Proxy Protocol: None**. Confirme o aviso de NetherNet experimental. O agente compartilha a rede do Crafty. O túnel NetherNet direto usa o plano Premium do Playit.
3. No túnel Bedrock, abra **Configuration help → Geyser**. Salve somente o token privado da configuração como **`PLAYIT_NETHERNET_TOKEN`** nos Codespaces Secrets. Rode o setup novamente com a sessão atualizada. Se o Paper já estiver rodando e você não tiver configurado a API do Crafty, use **Restart**. No console, procure a confirmação de registro no serviço de sinalização.
4. No **Java**, use o endereço exibido no túnel Minecraft Java. No **Bedrock**, use o hostname do túnel NetherNet com porta **19132**. Os dois entram no mesmo Paper, com Floodgate para contas Bedrock e autenticação online para Java. Para exibir os endereços no setup, preencha `PLAYIT_JAVA_ADDRESS` e `PLAYIT_BEDROCK_ADDRESS` no `.env`.

[Guia Geyser + Playit](https://playit.gg/support/use-geyser-with-playit/) · [Configuração NXS](https://github.com/playit-cloud/playit-agent/releases/tag/v1.2.0)

## Feira, PvP e backups

- **Feira da Vila.** Abra com `/shop`. Os preços debitam moeda virtual do EssentialsX via VaultUnlocked. Use `/sellall` para vender itens aceitos. Os saldos começam em zero.
- **PvP.** Começa desligado. Para ligar a janela por hora real, coloque `SMP_PVP_ENABLED=true` no `.env`, rode o setup e reinicie o Paper pelo Crafty se a API opcional não estiver configurada. O horário é o de Brasília. Há avisos às **:55** e **:59**, e PvP de **:00** a **:14:59**. A regra consulta o relógio a cada ataque, inclusive após reiniciar. O spawn do mundo principal fica protegido sempre, com região `smp_spawn` no WorldGuard criada no primeiro start.
- **Retomar.** Reabra o mesmo Codespace e execute `bash scripts/setup.sh`. O autostart do Crafty retoma o Paper se o contêiner tiver parado. Se você parou só o Paper pelo painel, use **Start** ou a API opcional. O servidor fica indisponível enquanto o Codespace estiver parado.
- **Backup.** Em **SMP → Backups**, crie um backup da pasta inteira do servidor. Para uma cópia consistente, pare o Paper no painel antes, execute o backup e então inicie de novo. Os backups ficam em `/workspaces/smp-minecraft-data/backups`. Baixe uma cópia pelo painel antes de excluir o Codespace. Trate o backup como privado porque ele inclui as configurações do Geyser e as chaves do Floodgate.
