//! Diario do desfazer: cada valor antigo e gravado em disco ANTES da mudanca.

use serde::{Deserialize, Serialize};
use std::collections::HashSet;
use std::fs::File;
use std::io::Write;
use std::path::Path;

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Old {
    pub kind: u32,
    pub hex: String,
}

#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
#[serde(tag = "t")]
pub enum Undo {
    Reg { path: String, name: String, old: Option<Old> },
    /// chave criada por nos: no desfazer ela sai, se tiver ficado vazia
    Key { path: String },
    Svc { name: String, start: u32, delayed: bool },
    Task { path: String },
    Power { scheme: String, sub: String, setting: String, value: u32 },
    Scheme { guid: String },
    Hibernate,
    MemCompression,
    MemCompressionOff,
    UsbPower { instance: String },
    /// DNS fixo que a placa tinha; vazio = automatico
    Dns { guid: String, servers: String },
    Wallpaper { path: String },
}

/// Uma linha do diario: o ajuste dono da mudanca e como voltar atras.
#[derive(Serialize, Deserialize, Debug, Clone, PartialEq)]
pub struct Line {
    pub id: String,
    #[serde(flatten)]
    pub undo: Undo,
}

fn key(u: &Undo) -> String {
    match u {
        Undo::Reg { path, name, .. } => format!("reg|{path}|{name}"),
        Undo::Power { scheme, sub, setting, .. } => format!("power|{scheme}|{sub}|{setting}"),
        Undo::Dns { guid, .. } => format!("dns|{guid}"),
        Undo::Wallpaper { .. } => "wallpaper".into(),
        other => serde_json::to_string(other).unwrap_or_default(),
    }
    .to_lowercase()
}

pub struct Journal {
    /// ajuste sendo aplicado agora
    pub id: String,
    file: File,
    seen: HashSet<String>,
}

impl Journal {
    pub fn create(path: &Path) -> std::io::Result<Self> {
        Ok(Self { id: String::new(), file: File::options().create_new(true).append(true).open(path)?, seen: HashSet::new() })
    }

    /// Continua um diario que ja existe, sem perder os valores originais.
    pub fn resume(path: &Path) -> std::io::Result<Self> {
        let old = std::fs::read_to_string(path).unwrap_or_default();
        let seen = old.lines().filter_map(|l| serde_json::from_str::<Line>(l).ok()).map(|l| key(&l.undo)).collect();
        Ok(Self { id: String::new(), file: File::options().create(true).append(true).open(path)?, seen })
    }

    /// Guarda so a primeira vez de cada item: o valor original e o que importa.
    pub fn add(&mut self, u: Undo) -> Result<(), String> {
        let key = key(&u);
        if self.seen.contains(&key) {
            return Ok(());
        }
        let mut line = serde_json::to_string(&Line { id: self.id.clone(), undo: u }).map_err(|e| e.to_string())?;
        line.push('\n');
        self.file.write_all(line.as_bytes()).and_then(|_| self.file.sync_data()).map_err(|e| e.to_string())?;
        self.seen.insert(key);
        Ok(())
    }

    pub fn is_empty(&self) -> bool {
        self.seen.is_empty()
    }
}
