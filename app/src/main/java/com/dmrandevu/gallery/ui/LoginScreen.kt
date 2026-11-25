package com.dmrandevu.gallery.ui

import androidx.compose.foundation.Image
import androidx.compose.foundation.background
import androidx.compose.foundation.gestures.detectTapGestures
import androidx.compose.foundation.layout.Arrangement
import androidx.compose.foundation.layout.Box
import androidx.compose.foundation.layout.Column
import androidx.compose.foundation.layout.Row
import androidx.compose.foundation.layout.fillMaxSize
import androidx.compose.foundation.layout.fillMaxWidth
import androidx.compose.foundation.layout.height
import androidx.compose.foundation.layout.padding
import androidx.compose.foundation.layout.safeDrawingPadding
import androidx.compose.foundation.layout.size
import androidx.compose.foundation.rememberScrollState
import androidx.compose.foundation.shape.RoundedCornerShape
import androidx.compose.foundation.text.KeyboardOptions
import androidx.compose.foundation.verticalScroll
import androidx.compose.material3.AlertDialog
import androidx.compose.material3.Button
import androidx.compose.material3.ButtonDefaults
import androidx.compose.material3.CircularProgressIndicator
import androidx.compose.material3.MaterialTheme
import androidx.compose.material3.OutlinedButton
import androidx.compose.material3.OutlinedTextField
import androidx.compose.material3.Text
import androidx.compose.material3.TextButton
import androidx.compose.runtime.Composable
import androidx.compose.runtime.getValue
import androidx.compose.runtime.mutableStateOf
import androidx.compose.runtime.saveable.rememberSaveable
import androidx.compose.runtime.setValue
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.draw.clip
import androidx.compose.ui.graphics.Color
import androidx.compose.ui.input.pointer.pointerInput
import androidx.compose.ui.platform.LocalContext
import androidx.compose.ui.platform.LocalUriHandler
import androidx.compose.ui.res.colorResource
import androidx.compose.ui.res.painterResource
import androidx.compose.ui.res.stringResource
import androidx.compose.ui.text.input.KeyboardCapitalization
import androidx.compose.ui.text.input.KeyboardType
import androidx.compose.ui.text.input.PasswordVisualTransformation
import androidx.compose.ui.text.style.TextAlign
import androidx.compose.ui.unit.dp
import com.dmrandevu.gallery.R
import com.dmrandevu.gallery.data.AccountSession
import com.dmrandevu.gallery.data.AccountState
import com.dmrandevu.gallery.data.SignInError

/** Mağaza kayıtlarındaki politika ve koşullar; iki mağaza da uygulamanın içinden açılmasını istiyor. */
const val PRIVACY_POLICY_URL = "https://cheto.ai/privacy"
const val TERMS_OF_USE_URL = "https://cheto.ai/terms"

/**
 * Giriş: yalnızca "Instagram ile giriş yap". Sunucu adresi, kullanıcı adı ve şifre sorulmuyor;
 * sunucu her zaman cheto.ai ve hesap Instagram'dan geliyor.
 *
 * DEMO GİRİŞİ: mağaza incelemesi Instagram hesabı açamıyor; onlara verilen demo kullanıcı adı ve
 * şifresi logoya uzun basınca açılan pencereye yazılıyor. Sıradan kullanıcı onu hiç görmüyor.
 */
@Composable
fun LoginScreen(state: AccountState.SignedOut, account: AccountSession) {
    val context = LocalContext.current
    val uriHandler = LocalUriHandler.current
    var demoOpen by rememberSaveable { mutableStateOf(false) }

    Column(
        modifier = Modifier
            .fillMaxSize()
            .safeDrawingPadding()
            .verticalScroll(rememberScrollState())
            .padding(horizontal = 28.dp, vertical = 24.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Box(
            modifier = Modifier
                .size(96.dp)
                .clip(RoundedCornerShape(24.dp))
                .background(colorResource(R.color.ic_launcher_background))
                .pointerInput(Unit) { detectTapGestures(onLongPress = { demoOpen = true }) },
            contentAlignment = Alignment.Center
        ) {
            Image(
                painter = painterResource(R.drawable.ic_launcher_foreground),
                contentDescription = null,
                modifier = Modifier.size(132.dp)
            )
        }

        Text(
            text = stringResource(R.string.login_title),
            style = MaterialTheme.typography.headlineMedium,
            color = Color.White,
            modifier = Modifier.padding(top = 20.dp)
        )
        Text(
            text = stringResource(R.string.login_tagline),
            style = MaterialTheme.typography.bodyLarge,
            color = Color.White.copy(alpha = 0.75f),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 8.dp)
        )

        Button(
            onClick = { account.startSignIn { url -> openInBrowser(context, url) } },
            enabled = !state.busy,
            colors = ButtonDefaults.buttonColors(containerColor = Color.White, contentColor = Color.Black),
            modifier = Modifier
                .fillMaxWidth()
                .padding(top = 40.dp)
                .height(52.dp)
        ) {
            if (state.busy) {
                CircularProgressIndicator(
                    color = Color.Black,
                    strokeWidth = 2.dp,
                    modifier = Modifier
                        .padding(end = 12.dp)
                        .size(18.dp)
                )
            }
            Text(stringResource(R.string.login_instagram), style = MaterialTheme.typography.titleMedium)
        }

        Text(
            text = stringResource(R.string.login_instagram_hint),
            style = MaterialTheme.typography.bodySmall,
            color = Color.White.copy(alpha = 0.6f),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 12.dp)
        )

        state.error?.let { error ->
            Text(
                text = signInErrorText(error),
                color = MaterialTheme.colorScheme.error,
                textAlign = TextAlign.Center,
                modifier = Modifier.padding(top = 20.dp)
            )
        }

        Text(
            text = stringResource(R.string.login_terms_notice),
            style = MaterialTheme.typography.bodySmall,
            color = Color.White.copy(alpha = 0.5f),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 40.dp)
        )
        Row(horizontalArrangement = Arrangement.Center) {
            TextButton(onClick = { uriHandler.openUri(TERMS_OF_USE_URL) }) {
                Text(stringResource(R.string.terms_of_use))
            }
            TextButton(onClick = { uriHandler.openUri(PRIVACY_POLICY_URL) }) {
                Text(stringResource(R.string.settings_privacy))
            }
        }
    }

    if (demoOpen) {
        DemoLoginDialog(
            busy = state.busy,
            onSubmit = { user, pass ->
                demoOpen = false
                account.demoSignIn(user, pass)
            },
            onDismiss = { demoOpen = false }
        )
    }
}

@Composable
fun signInErrorText(error: SignInError): String = when (error) {
    SignInError.Network -> stringResource(R.string.login_error_network)
    SignInError.Closed -> stringResource(R.string.login_error_closed)
    SignInError.Expired -> stringResource(R.string.login_error_expired)
    SignInError.BadLogin -> stringResource(R.string.login_error_bad_login)
    SignInError.NoInstagram -> stringResource(R.string.login_error_no_instagram)
    is SignInError.Server -> error.message
}

@Composable
private fun DemoLoginDialog(busy: Boolean, onSubmit: (String, String) -> Unit, onDismiss: () -> Unit) {
    var username by rememberSaveable { mutableStateOf("") }
    var password by rememberSaveable { mutableStateOf("") }
    // Sunucu kullanıcı adını yazıldığı gibi arıyor; klavyenin büyük harfi ya da düzeltmesi doğru
    // bir şifreyi yanlış gösterir.
    val identifier = KeyboardOptions(capitalization = KeyboardCapitalization.None, autoCorrectEnabled = false)
    AlertDialog(
        onDismissRequest = onDismiss,
        title = { Text(stringResource(R.string.login_demo_title)) },
        text = {
            Column {
                OutlinedTextField(
                    value = username,
                    onValueChange = { username = it },
                    label = { Text(stringResource(R.string.login_username)) },
                    singleLine = true,
                    keyboardOptions = identifier,
                    modifier = Modifier.fillMaxWidth()
                )
                OutlinedTextField(
                    value = password,
                    onValueChange = { password = it },
                    label = { Text(stringResource(R.string.login_password)) },
                    singleLine = true,
                    visualTransformation = PasswordVisualTransformation(),
                    keyboardOptions = KeyboardOptions(keyboardType = KeyboardType.Password),
                    modifier = Modifier
                        .fillMaxWidth()
                        .padding(top = 8.dp)
                )
            }
        },
        confirmButton = {
            TextButton(
                onClick = { onSubmit(username, password) },
                enabled = !busy && username.isNotBlank() && password.isNotEmpty()
            ) { Text(stringResource(R.string.login_submit)) }
        },
        dismissButton = {
            TextButton(onClick = onDismiss) { Text(stringResource(R.string.cancel)) }
        }
    )
}

/** Saklı anahtar sunucuya soruluyor. */
@Composable
fun CheckingScreen() {
    Box(Modifier.fillMaxSize(), contentAlignment = Alignment.Center) {
        Column(horizontalAlignment = Alignment.CenterHorizontally) {
            CircularProgressIndicator()
            Text(
                text = stringResource(R.string.checking_session),
                color = Color.White,
                modifier = Modifier.padding(top = 16.dp)
            )
        }
    }
}

/** Anahtar var ama sunucuya ulaşılamadı: oturum kapatılmıyor, yeniden deneniyor. */
@Composable
fun UnreachableScreen(onRetry: () -> Unit, onSignOut: () -> Unit) {
    Column(
        modifier = Modifier
            .fillMaxSize()
            .padding(28.dp),
        horizontalAlignment = Alignment.CenterHorizontally,
        verticalArrangement = Arrangement.Center
    ) {
        Text(stringResource(R.string.unreachable_title), style = MaterialTheme.typography.titleLarge, color = Color.White)
        Text(
            text = stringResource(R.string.unreachable_body),
            color = Color.White.copy(alpha = 0.7f),
            textAlign = TextAlign.Center,
            modifier = Modifier.padding(top = 8.dp)
        )
        Button(onClick = onRetry, modifier = Modifier.padding(top = 24.dp)) {
            Text(stringResource(R.string.retry))
        }
        OutlinedButton(onClick = onSignOut, modifier = Modifier.padding(top = 8.dp)) {
            Text(stringResource(R.string.logout))
        }
    }
}
