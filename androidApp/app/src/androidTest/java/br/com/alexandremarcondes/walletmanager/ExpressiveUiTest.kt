package br.com.alexandremarcondes.walletmanager

import androidx.activity.ComponentActivity
import androidx.compose.material3.Text
import androidx.compose.runtime.CompositionLocalProvider
import androidx.compose.ui.platform.LocalDensity
import androidx.compose.ui.unit.Density
import androidx.compose.ui.test.junit4.v2.createAndroidComposeRule
import androidx.compose.ui.test.*
import br.com.alexandremarcondes.walletmanager.ui.components.ExpandableCard
import br.com.alexandremarcondes.walletmanager.ui.components.WordList
import br.com.alexandremarcondes.walletmanager.ui.navigation.AppNavigationDrawer
import br.com.alexandremarcondes.walletmanager.ui.theme.ApplicationTheme
import org.junit.Rule
import org.junit.Test
import org.junit.Assert.assertEquals

class ExpressiveUiTest {
    @get:Rule val compose = createAndroidComposeRule<ComponentActivity>()

    @Test fun drawerSelectsDestinationAndCloses() {
        compose.setContent { ApplicationTheme { AppNavigationDrawer() } }
        compose.onNodeWithContentDescription("Open navigation menu").performClick()
        compose.onNode(hasText("Derivation and legacy recovery") and hasClickAction()).performScrollTo().performClick()
        compose.onNodeWithContentDescription("Open navigation menu").assertIsDisplayed()
        compose.onNodeWithContentDescription("Open navigation menu").performClick()
        compose.onNode(hasText("Derivation and legacy recovery") and hasClickAction()).performScrollTo().assertIsSelected()
    }

    @Test fun cardExpandsAndCollapsesInDarkTheme() {
        compose.setContent {
            val density = LocalDensity.current
            CompositionLocalProvider(LocalDensity provides Density(density.density, 2f)) {
                ApplicationTheme(useDarkTheme = true) {
                    ExpandableCard(title = "Public test card") { Text("Expanded content") }
                }
            }
        }
        compose.onNodeWithText("Expanded content").assertDoesNotExist()
        compose.onNodeWithText("Public test card").performClick()
        compose.onNodeWithText("Expanded content").assertIsDisplayed()
        compose.onNodeWithText("Public test card").performClick()
        compose.onNodeWithText("Expanded content").assertDoesNotExist()
    }

    @Test fun disabledMnemonicChipCannotRemoveWords() {
        var removals = 0
        compose.setContent {
            ApplicationTheme {
                WordList(wordlist = arrayOf("abandon"), enabled = false) { removals++ }
            }
        }
        compose.onNodeWithText("1. abandon").assertIsNotEnabled().performClick()
        compose.runOnIdle { assertEquals(0, removals) }
    }
}
