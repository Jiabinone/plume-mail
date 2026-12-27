use crate::error::{CoreError, Result};
use crate::types::SecretSource;
use aes_gcm::{
    Aes256Gcm, Nonce,
    aead::{Aead, KeyInit},
};
use base64::{Engine as _, engine::general_purpose::STANDARD as B64};
use rand::RngCore;
use std::collections::BTreeMap;
use std::fmt;
use std::fs;
use std::path::{Path, PathBuf};
use std::process::Command;

#[derive(Clone, PartialEq, Eq)]
pub struct SecretValue(String);

impl SecretValue {
    pub fn new(value: impl Into<String>) -> Self {
        Self(value.into())
    }

    pub fn expose(&self) -> &str {
        &self.0
    }
}

impl fmt::Debug for SecretValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("SecretValue([REDACTED])")
    }
}

impl fmt::Display for SecretValue {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.write_str("[REDACTED]")
    }
}

/// AES-256-GCM encrypted key-value secret vault stored on disk alongside a 0600 master key.
#[derive(Clone)]
pub struct Vault {
    key: [u8; 32],
    store_path: PathBuf,
}

impl fmt::Debug for Vault {
    fn fmt(&self, f: &mut fmt::Formatter<'_>) -> fmt::Result {
        f.debug_struct("Vault")
            .field("store_path", &self.store_path)
            .field("key", &"[REDACTED]")
            .finish()
    }
}

impl Vault {
    pub fn open_in_dir(dir: &Path) -> Result<Self> {
        fs::create_dir_all(dir)?;
        let key_path = dir.join("master.key");
        let store_path = dir.join("vault.json");
        let key = load_or_create_master_key(&key_path)?;
        Ok(Self { key, store_path })
    }

    pub fn from_key_and_path(key: [u8; 32], store_path: PathBuf) -> Self {
        Self { key, store_path }
    }

    pub fn encrypt_string(&self, plaintext: &str) -> Result<String> {
        let cipher = Aes256Gcm::new_from_slice(&self.key)
            .map_err(|e| CoreError::Crypto(format!("invalid key: {e}")))?;
        let mut nonce_bytes = [0u8; 12];
        rand::thread_rng().fill_bytes(&mut nonce_bytes);
        let nonce = Nonce::from_slice(&nonce_bytes);
        let ciphertext = cipher
            .encrypt(nonce, plaintext.as_bytes())
            .map_err(|e| CoreError::Crypto(format!("encrypt failed: {e}")))?;
        let mut combined = Vec::with_capacity(12 + ciphertext.len());
        combined.extend_from_slice(&nonce_bytes);
        combined.extend_from_slice(&ciphertext);
        Ok(B64.encode(combined))
    }

    pub fn decrypt_string(&self, encoded: &str) -> Result<SecretValue> {
        let raw = B64
            .decode(encoded.trim())
            .map_err(|e| CoreError::Crypto(format!("invalid base64: {e}")))?;
        if raw.len() < 13 {
            return Err(CoreError::Crypto("ciphertext too short".to_owned()));
        }
        let (nonce_bytes, ciphertext) = raw.split_at(12);
        let cipher = Aes256Gcm::new_from_slice(&self.key)
            .map_err(|e| CoreError::Crypto(format!("invalid key: {e}")))?;
        let plaintext = cipher
            .decrypt(Nonce::from_slice(nonce_bytes), ciphertext)
            .map_err(|_| {
                CoreError::Crypto("decryption failed (wrong key or tampered)".to_owned())
            })?;
        let s = String::from_utf8(plaintext)
            .map_err(|e| CoreError::Crypto(format!("plaintext not utf8: {e}")))?;
        Ok(SecretValue::new(s))
    }

    pub fn set(&self, key_id: &str, secret: &SecretValue) -> Result<()> {
        let mut map = self.load_map()?;
        map.insert(key_id.to_owned(), self.encrypt_string(secret.expose())?);
        self.save_map(&map)
    }

    pub fn get(&self, key_id: &str) -> Result<SecretValue> {
        let map = self.load_map()?;
        let enc = map
            .get(key_id)
            .ok_or_else(|| CoreError::NotFound(format!("vault key '{key_id}'")))?;
        self.decrypt_string(enc)
    }

    pub fn delete(&self, key_id: &str) -> Result<()> {
        let mut map = self.load_map()?;
        map.remove(key_id);
        self.save_map(&map)
    }

    pub fn resolve(&self, source: &SecretSource) -> Result<SecretValue> {
        match source {
            SecretSource::Env { var } => std::env::var(var)
                .map(SecretValue::new)
                .map_err(|_| CoreError::Secret(format!("environment variable '{var}' not set"))),
            SecretSource::File { path } => {
                let contents = fs::read_to_string(path).map_err(|e| {
                    CoreError::Secret(format!("failed reading secret file '{path}': {e}"))
                })?;
                Ok(SecretValue::new(contents.trim_end_matches(['\r', '\n'])))
            }
            SecretSource::Vault { key_id } => self.get(key_id),
            SecretSource::Command { program, args } => {
                let output = Command::new(program).args(args).output().map_err(|e| {
                    CoreError::Secret(format!("failed executing secret command '{program}': {e}"))
                })?;
                if !output.status.success() {
                    return Err(CoreError::Secret(format!(
                        "secret command '{program}' exited with {}",
                        output.status
                    )));
                }
                let s = String::from_utf8(output.stdout).map_err(|e| {
                    CoreError::Secret(format!("secret command stdout not utf8: {e}"))
                })?;
                Ok(SecretValue::new(s.trim_end_matches(['\r', '\n'])))
            }
        }
    }

    fn load_map(&self) -> Result<BTreeMap<String, String>> {
        if !self.store_path.exists() {
            return Ok(BTreeMap::new());
        }
        let data = fs::read_to_string(&self.store_path)?;
        Ok(serde_json::from_str(&data)?)
    }

    fn save_map(&self, map: &BTreeMap<String, String>) -> Result<()> {
        let data = serde_json::to_string_pretty(map)?;
        write_private_file(&self.store_path, data.as_bytes())
    }
}

fn load_or_create_master_key(path: &Path) -> Result<[u8; 32]> {
    if let Ok(env_key) = std::env::var("PLUME_MASTER_KEY") {
        return decode_master_key(&env_key);
    }
    if let Ok(key_file) = std::env::var("PLUME_MASTER_KEY_FILE") {
        let content = fs::read_to_string(key_file)?;
        return decode_master_key(&content);
    }
    if path.exists() {
        let content = fs::read_to_string(path)?;
        return decode_master_key(&content);
    }
    let mut key = [0u8; 32];
    rand::thread_rng().fill_bytes(&mut key);
    let encoded = B64.encode(key);
    write_private_file(path, encoded.as_bytes())?;
    Ok(key)
}

fn decode_master_key(raw: &str) -> Result<[u8; 32]> {
    let bytes = B64
        .decode(raw.trim())
        .map_err(|e| CoreError::Crypto(format!("invalid master key base64: {e}")))?;
    let arr: [u8; 32] = bytes
        .try_into()
        .map_err(|_| CoreError::Crypto("master key must be 32 bytes".to_owned()))?;
    Ok(arr)
}

#[cfg(unix)]
pub fn write_private_file(path: &Path, content: &[u8]) -> Result<()> {
    use std::io::Write;
    use std::os::unix::fs::OpenOptionsExt;
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    let mut file = fs::OpenOptions::new()
        .create(true)
        .truncate(true)
        .write(true)
        .mode(0o600)
        .open(path)?;
    file.write_all(content)?;
    Ok(())
}

#[cfg(not(unix))]
pub fn write_private_file(path: &Path, content: &[u8]) -> Result<()> {
    if let Some(parent) = path.parent() {
        fs::create_dir_all(parent)?;
    }
    fs::write(path, content)?;
    Ok(())
}

#[cfg(test)]
mod tests {
    use super::*;

    #[test]
    fn secret_value_redacts_debug_and_display() {
        let secret = SecretValue::new("super-secret-password");
        assert!(!format!("{secret:?}").contains("super-secret-password"));
        assert!(!format!("{secret}").contains("super-secret-password"));
        assert_eq!(secret.expose(), "super-secret-password");
    }

    #[test]
    fn vault_encrypt_decrypt_roundtrip_and_tamper_detection() {
        let dir = std::env::temp_dir().join(format!("plume-vault-test-{}", uuid::Uuid::new_v4()));
        let vault = Vault::open_in_dir(&dir).unwrap();
        vault
            .set("acct_1", &SecretValue::new("my-app-pass-123"))
            .unwrap();
        assert_eq!(vault.get("acct_1").unwrap().expose(), "my-app-pass-123");

        let enc = vault.encrypt_string("hello-world").unwrap();
        let mut tampered = B64.decode(&enc).unwrap();
        let last = tampered.len() - 1;
        tampered[last] ^= 0xff;
        assert!(vault.decrypt_string(&B64.encode(tampered)).is_err());

        let _ = fs::remove_dir_all(&dir);
    }
}
