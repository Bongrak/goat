package si.goat.mobile.features.settingssuite

import androidx.compose.foundation.layout.*
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.selection.toggleable
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.*
import androidx.compose.runtime.Composable
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.semantics.Role
import androidx.compose.ui.unit.dp
import si.goat.mobile.ui.theme.GoatTheme
import si.goat.mobile.ui.theme.GoatTokens

@Composable
internal fun SettingsAccountDeleteForm(viewModel: SettingsSuiteViewModel, state: SettingsSuiteUiState) {
    val snapshot = (state.loadState as? SettingsSuiteLoadState.Loaded)?.snapshot ?: return
    val account = snapshot.account
    val form = state.deletionForm
    val primary = SettingsAccountDeletion.primaryEnvironment(snapshot.environments)
    val colors = GoatTheme.colors
    val page = SettingsPages.build(SettingsRoute.ACCOUNT_DELETE, snapshot, state.pageUi())
    Column(Modifier.fillMaxSize().verticalScroll(rememberScrollState()).padding(16.dp), verticalArrangement = Arrangement.spacedBy(16.dp)) {
        Text(SettingsAccountDeletion.title(account.deletionPending), style = MaterialTheme.typography.titleMedium, color = colors.foreground)
        page.sections.firstOrNull()?.footer?.let { Text(it, style = MaterialTheme.typography.bodyMedium, color = colors.foregroundMuted) }
        Row(Modifier.fillMaxWidth().heightIn(min = GoatTokens.MinTouchTarget).toggleable(form.acknowledged, role = Role.Checkbox) { viewModel.updateDeletionForm(form.copy(acknowledged = it)) }, verticalAlignment = Alignment.CenterVertically) {
            Checkbox(checked = form.acknowledged, onCheckedChange = null)
            Text(SettingsAccountDeletion.CHECKBOX, style = MaterialTheme.typography.bodyMedium, color = colors.foreground)
        }
        if (!account.deletionPending && account.email.trim().isNotEmpty()) {
            OutlinedTextField(value = form.email, onValueChange = { viewModel.updateDeletionForm(form.copy(email = it)) }, label = { Text(SettingsAccountDeletion.emailLabel(account.email)) }, modifier = Modifier.fillMaxWidth())
        }
        OutlinedTextField(value = form.phrase, onValueChange = { viewModel.updateDeletionForm(form.copy(phrase = it)) }, label = { Text(SettingsAccountDeletion.PHRASE_LABEL) }, modifier = Modifier.fillMaxWidth())
        Button(onClick = viewModel::submitDeletion, enabled = SettingsAccountDeletion.canSubmit(account, form, primary != null, primary?.penTarget != null, state.isMutating), colors = ButtonDefaults.buttonColors(containerColor = colors.danger, contentColor = colors.onPrimary)) {
            Text(SettingsAccountDeletion.buttonLabel(account.deletionPending, form.submitting, state.isMutating))
        }
    }
}
