//! The preferences a person sets in the local app that its host needs to know
//! (`client_settings_get`, `client_settings_update`; saved in `<dataDir>/settings/client.json`).

use schemars::JsonSchema;
use serde::{Deserialize, Serialize};
use ts_rs::TS;

/// Preferences owned by the local client settings commands.
#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, TS, JsonSchema)]
#[serde(rename_all = "camelCase")]
pub struct ClientPreferences {
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "String")]
    pub onboarding_started_at: Option<String>,
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "String")]
    pub onboarding_completed_at: Option<String>,
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "crate::ModelSelection")]
    pub default_model_selection: Option<crate::ModelSelection>,
    /// Whether agents are told to mark the key parts of long answers (`:hl1[...]`). The app sends
    /// it when a person turns answer highlights off or on; absent until then.
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "bool")]
    pub answer_highlights_enabled: Option<bool>,
}

#[derive(Debug, Clone, Default, PartialEq, Eq, Serialize, Deserialize, TS, JsonSchema)]
#[serde(rename_all = "camelCase", deny_unknown_fields)]
pub struct ClientPreferencesPatch {
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "String")]
    pub onboarding_started_at: Option<String>,
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "String")]
    pub onboarding_completed_at: Option<String>,
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::project_ops::present_client_selection"
    )]
    #[ts(optional = nullable, as = "Option<crate::project_ops::ClosedModelSelection>")]
    #[schemars(with = "Option<crate::project_ops::ClosedModelSelection>")]
    pub default_model_selection: Option<Option<crate::ModelSelection>>,
    /// Whether agents are told to mark the key parts of long answers (`:hl1[...]`). The app sends
    /// it when a person turns answer highlights off or on; absent until then.
    #[serde(
        default,
        skip_serializing_if = "Option::is_none",
        deserialize_with = "crate::serde_util::present_nonnull"
    )]
    #[ts(optional)]
    #[schemars(with = "bool")]
    pub answer_highlights_enabled: Option<bool>,
}

impl crate::CommandValue {
    /// Answers a client settings command: every saved preference, over what `self` holds.
    pub fn with_client_preferences(self, saved: ClientPreferences) -> Self {
        Self {
            onboarding_started_at: saved.onboarding_started_at,
            onboarding_completed_at: saved.onboarding_completed_at,
            default_model_selection: saved.default_model_selection,
            answer_highlights_enabled: saved.answer_highlights_enabled,
            ..self
        }
    }
}
