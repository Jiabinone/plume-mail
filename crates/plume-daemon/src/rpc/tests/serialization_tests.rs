use super::super::ok_serialized;
use plume_protocol::ERR_INTERNAL;
use serde::Serialize;
use serde_json::json;

struct FailingSerialize;
impl Serialize for FailingSerialize {
    fn serialize<S>(&self, _serializer: S) -> Result<S::Ok, S::Error>
    where
        S: serde::Serializer,
    {
        Err(serde::ser::Error::custom(
            "intentional serialization failure",
        ))
    }
}

#[test]
fn ok_serialized_returns_structured_internal_error_on_serialization_failure() {
    let ok = ok_serialized("req-1", json!({ "ok": true }));
    assert!(ok.error.is_none());
    assert_eq!(ok.result.unwrap()["ok"], true);

    let err = ok_serialized("req-2", FailingSerialize);
    assert!(err.result.is_none());
    let rpc_err = err.error.expect("failing Serialize must produce RpcError");
    assert_eq!(rpc_err.code, ERR_INTERNAL);
    assert!(
        rpc_err
            .message
            .contains("intentional serialization failure")
    );
}
