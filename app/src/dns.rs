//! Teste e troca de DNS.

use crate::journal::{Journal, Undo};
use crate::system as sys;
use serde::Serialize;
use std::net::UdpSocket;
use std::time::{Duration, Instant};

struct Server {
    id: &'static str,
    name: &'static str,
    v4: [&'static str; 2],
    v6: [&'static str; 2],
}

const SERVERS: [Server; 4] = [
    Server { id: "DnsCloudflare", name: "Cloudflare", v4: ["1.1.1.1", "1.0.0.1"], v6: ["2606:4700:4700::1111", "2606:4700:4700::1001"] },
    Server { id: "DnsGoogle", name: "Google", v4: ["8.8.8.8", "8.8.4.4"], v6: ["2001:4860:4860::8888", "2001:4860:4860::8844"] },
    Server { id: "DnsQuad9", name: "Quad9", v4: ["9.9.9.9", "149.112.112.112"], v6: ["2620:fe::fe", "2620:fe::9"] },
    Server { id: "DnsOpenDNS", name: "OpenDNS", v4: ["208.67.222.222", "208.67.220.220"], v6: ["2620:119:35::35", "2620:119:53::53"] },
];

#[derive(Serialize)]
pub struct Row {
    id: String,
    name: String,
    /// mediana em ms; None = nao respondeu
    ms: Option<f64>,
    current: bool,
}

fn query(name: &str, id: u16) -> Vec<u8> {
    let mut q = vec![(id >> 8) as u8, id as u8, 1, 0, 0, 1, 0, 0, 0, 0, 0, 0];
    for part in name.split('.') {
        q.push(part.len() as u8);
        q.extend(part.bytes());
    }
    q.extend([0, 0, 1, 0, 1]);
    q
}

fn latency(ip: &str) -> Option<f64> {
    const NAMES: [&str; 8] =
        ["www.microsoft.com", "www.google.com", "store.steampowered.com", "www.epicgames.com", "discord.com", "www.youtube.com", "github.com", "www.cloudflare.com"];
    let s = UdpSocket::bind("0.0.0.0:0").ok()?;
    s.set_read_timeout(Some(Duration::from_millis(1200))).ok()?;
    s.connect((ip, 53)).ok()?;
    let (mut times, mut fails) = (vec![], 0);
    for (i, name) in NAMES.iter().chain(NAMES.iter()).enumerate() {
        let id = 0x5300 + i as u16;
        let start = Instant::now();
        s.send(&query(name, id)).ok()?;
        let mut buf = [0u8; 1500];
        loop {
            match s.recv(&mut buf) {
                // resposta atrasada de uma pergunta anterior nao conta
                Ok(n) if n > 12 && buf[..2] != id.to_be_bytes() => continue,
                Ok(_) => times.push(start.elapsed().as_secs_f64() * 1000.0),
                Err(_) => fails += 1,
            }
            break;
        }
        if fails > 2 {
            return None;
        }
    }
    times.sort_by(f64::total_cmp);
    times.get(times.len().saturating_sub(1) / 2).map(|t| (t * 10.0).round() / 10.0)
}

/// IPv4 dos DNS em uso nas placas conectadas.
fn current() -> Vec<String> {
    sys::powershell(
        "Get-NetAdapter -Physical | Where-Object Status -eq 'Up' | ForEach-Object { (Get-DnsClientServerAddress -InterfaceIndex $_.ifIndex -AddressFamily IPv4).ServerAddresses } | Select-Object -Unique",
        "",
    )
    .unwrap_or_default()
    .lines()
    .map(|l| l.trim().to_string())
    .filter(|l| !l.is_empty())
    .collect()
}

pub fn test() -> Vec<Row> {
    let cur = current();
    let mut jobs: Vec<(String, String, String, bool)> = SERVERS
        .iter()
        .map(|s| (s.id.into(), s.name.into(), s.v4[0].into(), cur.first().is_some_and(|c| s.v4.contains(&c.as_str()))))
        .collect();
    if let Some(ip) = cur.first().filter(|_| !jobs.iter().any(|j| j.3)) {
        jobs.push(("DnsNow".into(), ip.clone(), ip.clone(), true));
    }
    // um de cada vez, para um teste nao atrapalhar o outro
    let mut rows: Vec<Row> = jobs.into_iter().map(|(id, name, ip, current)| Row { ms: latency(&ip), id, name, current }).collect();
    rows.sort_by(|a, b| a.ms.unwrap_or(f64::MAX).total_cmp(&b.ms.unwrap_or(f64::MAX)));
    rows
}

/// O DNS fixo de cada placa conectada (vazio = automatico), para poder voltar depois.
fn saved() -> Result<Vec<(String, String)>, String> {
    let out = sys::powershell(
        "foreach ($n in @(Get-NetAdapter -Physical | Where-Object Status -eq 'Up')) { $s = foreach ($k in 'Tcpip', 'Tcpip6') { (Get-ItemProperty -LiteralPath \"HKLM:\\SYSTEM\\CurrentControlSet\\Services\\$k\\Parameters\\Interfaces\\$($n.InterfaceGuid)\" -ErrorAction SilentlyContinue).NameServer }; \
         $n.InterfaceGuid + '|' + ((($s -join ',') -split '[,\\s]+' | Where-Object { $_ }) -join ',') }",
        "",
    )?;
    Ok(out.lines().filter_map(|l| l.trim().split_once('|')).map(|(g, s)| (g.to_string(), s.to_string())).collect())
}

/// `id` da lista, ou "DnsAuto" para voltar ao DNS do roteador.
pub fn apply(id: &str, j: &mut Journal) -> Result<(), String> {
    let list = match SERVERS.iter().find(|s| s.id == id) {
        Some(s) => (s.v4.join(","), s.v6.join(",")),
        None if id == "DnsAuto" => Default::default(),
        None => return Err("DNS desconhecido".into()),
    };
    let nics = saved()?;
    if nics.is_empty() {
        return Err("nenhuma placa de rede conectada".into());
    }
    for (guid, old) in &nics {
        j.add(Undo::Dns { guid: guid.clone(), servers: old.clone() })?;
    }
    for (guid, _) in &nics {
        // IPv6 so onde a placa tem IPv6 de verdade
        sys::powershell(
            "$g, $v4, $v6 = $env:SX_ARG -split '\\|'; $n = Get-NetAdapter -Physical | Where-Object InterfaceGuid -eq $g; \
             if (-not $v4) { Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ResetServerAddresses } else { \
               $l = @($v4 -split ','); if (Get-NetIPAddress -InterfaceIndex $n.ifIndex -AddressFamily IPv6 -ErrorAction SilentlyContinue | Where-Object { $_.IPAddress -notmatch '^fe80' }) { $l += $v6 -split ',' }; \
               Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ServerAddresses $l }; Clear-DnsClientCache",
            &format!("{guid}|{}|{}", list.0, list.1),
        )?;
    }
    Ok(())
}

pub fn restore(guid: &str, servers: &str) -> Result<(), String> {
    sys::powershell(
        "$g, $s = $env:SX_ARG -split '\\|'; $n = Get-NetAdapter -Physical | Where-Object InterfaceGuid -eq $g; if ($n) { \
         if ($s) { Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ServerAddresses @($s -split ',') } else { Set-DnsClientServerAddress -InterfaceIndex $n.ifIndex -ResetServerAddresses }; Clear-DnsClientCache }",
        &format!("{guid}|{servers}"),
    )
    .map(drop)
}

#[cfg(test)]
mod tests {
    #[test]
    fn builds_dns_question() {
        let q = super::query("a.bc", 0x1234);
        assert_eq!(q[..2], [0x12, 0x34]);
        assert_eq!(q[12..], [1, b'a', 2, b'b', b'c', 0, 0, 1, 0, 1]);
    }

    /// So leitura: cargo test guarda_dns -- --ignored --nocapture
    #[test]
    #[ignore]
    fn guarda_dns() {
        let nics = super::saved().unwrap();
        println!("PLACAS {}", nics.len());
        assert!(!nics.is_empty() && nics.iter().all(|n| n.0.starts_with('{') && n.0.ends_with('}') && !n.1.contains(' ')));
    }

    /// So leitura: cargo test velocidade -- --ignored --nocapture
    #[test]
    #[ignore]
    fn velocidade() {
        let rows: Vec<_> = super::test().into_iter().map(|r| (if r.id == "DnsNow" { "atual".into() } else { r.name }, r.ms, r.current)).collect();
        println!("DNS {rows:?}");
    }
}
