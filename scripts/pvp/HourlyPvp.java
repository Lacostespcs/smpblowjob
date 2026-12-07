package smp;

import com.sk89q.worldedit.bukkit.BukkitAdapter;
import com.sk89q.worldedit.math.BlockVector3;
import com.sk89q.worldguard.WorldGuard;
import com.sk89q.worldguard.protection.flags.Flags;
import com.sk89q.worldguard.protection.flags.StateFlag;
import com.sk89q.worldguard.protection.managers.RegionManager;
import com.sk89q.worldguard.protection.regions.ProtectedCuboidRegion;
import java.time.LocalDateTime;
import java.time.ZoneId;
import me.playbosswar.com.CommandTimerPlugin;
import me.playbosswar.com.enums.Gender;
import me.playbosswar.com.tasks.TaskCommand;
import me.playbosswar.com.tasks.TaskInterval;
import net.kyori.adventure.text.Component;
import org.bukkit.Bukkit;
import org.bukkit.GameRules;
import org.bukkit.Location;
import org.bukkit.World;
import org.bukkit.command.ConsoleCommandSender;
import org.bukkit.entity.Player;
import org.bukkit.event.EventHandler;
import org.bukkit.event.Listener;
import org.bukkit.event.entity.EntityDamageEvent;
import org.bukkit.event.server.ServerLoadEvent;
import org.bukkit.event.world.WorldLoadEvent;
import org.bukkit.plugin.java.JavaPlugin;

public final class HourlyPvp extends JavaPlugin implements Listener {
    private static final ZoneId ZONE = ZoneId.of("America/Sao_Paulo");
    private static final String SPAWN_REGION = "smp_spawn";
    private static final String TIMER = "SmpPvpRelogio";
    private final boolean enabled = Boolean.getBoolean("smp.pvp.enabled");
    private final int radius = Integer.getInteger("smp.spawn.radius", 32);
    private LocalDateTime lastAnnouncement;
    private World spawnWorld;

    @Override
    public void onEnable() {
        Bukkit.getPluginManager().registerEvents(this, this);
        getCommand("smppvpclock").setExecutor((sender, command, label, args) -> {
            if (sender instanceof ConsoleCommandSender) {
                announce();
            }
            return true;
        });
    }

    @EventHandler
    public void onServerLoad(ServerLoadEvent event) {
        spawnWorld = Bukkit.getWorlds().getFirst();
        protectSpawn(spawnWorld);
        if (!configureTimer() && enabled) {
            Bukkit.getScheduler().runTaskTimer(this, this::announce, 1L, 100L);
        }
        syncWorldRules();
        Bukkit.getScheduler().runTaskTimer(this, this::syncWorldRules, 1L, 20L);
        announce();
    }

    @EventHandler
    public void onWorldLoad(WorldLoadEvent event) {
        event.getWorld().setGameRule(GameRules.PVP, pvpOpen());
    }

    private boolean pvpOpen() {
        return enabled && LocalDateTime.now(ZONE).getMinute() < 15;
    }

    private void syncWorldRules() {
        boolean open = pvpOpen();
        for (World world : Bukkit.getWorlds()) {
            if (!Boolean.valueOf(open).equals(world.getGameRuleValue(GameRules.PVP))) {
                world.setGameRule(GameRules.PVP, open);
            }
        }
    }

    private void protectSpawn(World world) {
        RegionManager manager = WorldGuard.getInstance().getPlatform().getRegionContainer()
            .get(BukkitAdapter.adapt(world));
        if (manager == null) {
            getLogger().warning("WorldGuard sem gerenciador para o mundo principal. A proteção local continua ativa.");
            return;
        }
        var region = manager.getRegion(SPAWN_REGION);
        if (region == null) {
            Location spawn = world.getSpawnLocation();
            int x = spawn.getBlockX();
            int z = spawn.getBlockZ();
            region = new ProtectedCuboidRegion(SPAWN_REGION,
                BlockVector3.at(x - radius, world.getMinHeight(), z - radius),
                BlockVector3.at(x + radius, world.getMaxHeight() - 1, z + radius));
            region.setPriority(100);
            manager.addRegion(region);
        }
        region.setFlag(Flags.PVP, StateFlag.State.DENY);
    }

    private boolean configureTimer() {
        if (!Bukkit.getPluginManager().isPluginEnabled("CommandTimer")) {
            return false;
        }
        try {
            var tasks = CommandTimerPlugin.getInstance().getTasksManager();
            var task = tasks.getTaskByName(TIMER);
            if (task == null && enabled) {
                task = tasks.createTask();
                task.setName(TIMER);
                task.setInterval(new TaskInterval(0, 0, 0, 5));
                task.addCommand(new TaskCommand("smppvpclock", Gender.CONSOLE));
            }
            if (task != null && task.isActive() != enabled) {
                task.setActive(enabled);
            }
            return true;
        } catch (RuntimeException | LinkageError error) {
            getLogger().warning("CommandTimer indisponível. Usando o agendador do Paper para os avisos.");
            return false;
        }
    }

    private void announce() {
        if (!enabled) {
            return;
        }
        LocalDateTime now = LocalDateTime.now(ZONE).withSecond(0).withNano(0);
        if (now.equals(lastAnnouncement)) {
            return;
        }
        String message = switch (now.getMinute()) {
            case 55 -> "O PvP abre em 5 minutos.";
            case 59 -> "O PvP abre em 1 minuto.";
            case 0 -> "PvP liberado por 15 minutos fora do spawn!";
            case 15 -> "O PvP foi encerrado até a próxima hora.";
            default -> null;
        };
        if (message != null) {
            lastAnnouncement = now;
            Bukkit.broadcast(Component.text("[SMP] " + message));
        }
    }

    @EventHandler(ignoreCancelled = true)
    public void onPlayerDamage(EntityDamageEvent event) {
        if (!(event.getEntity() instanceof Player target)
                || !(event.getDamageSource().getCausingEntity() instanceof Player attacker)
                || attacker.equals(target)) {
            return;
        }
        if (insideSpawn(target) || insideSpawn(attacker)
                || !pvpOpen()) {
            event.setCancelled(true);
        }
    }

    private boolean insideSpawn(Player player) {
        if (!player.getWorld().equals(spawnWorld)) {
            return false;
        }
        Location spawn = spawnWorld.getSpawnLocation();
        Location position = player.getLocation();
        return Math.abs(position.getBlockX() - spawn.getBlockX()) <= radius
            && Math.abs(position.getBlockZ() - spawn.getBlockZ()) <= radius;
    }
}
