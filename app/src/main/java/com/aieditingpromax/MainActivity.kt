package com.aieditingpromax

import android.os.Bundle
import androidx.activity.ComponentActivity
import androidx.activity.compose.setContent
import androidx.compose.foundation.layout.*
import androidx.compose.foundation.lazy.LazyColumn
import androidx.compose.foundation.lazy.items
import androidx.compose.material3.*
import androidx.compose.runtime.*
import androidx.compose.ui.Alignment
import androidx.compose.ui.Modifier
import androidx.compose.ui.text.font.FontWeight
import androidx.compose.ui.unit.dp

data class FeatureItem(
    val title: String,
    val description: String
)

class MainActivity : ComponentActivity() {
    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        setContent {
            MaterialTheme {
                Surface(
                    modifier = Modifier.fillMaxSize(),
                    color = MaterialTheme.colorScheme.background
                ) {
                    AiEditingProMaxScreen()
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AiEditingProMaxScreen() {
    val features = remember {
        listOf(
            FeatureItem(
                title = "Generative AI Scene & Background",
                description = "Replace video backgrounds and scenes using generative AI instead of basic filters."
            ),
            FeatureItem(
                title = "Voice & Chat Editing Workflow",
                description = "Edit videos simply by speaking with voice or typing prompts in chat."
            ),
            FeatureItem(
                title = "Auto-Captions",
                description = "Generate captions automatically for your video timeline."
            ),
            FeatureItem(
                title = "Smart Scene Extension",
                description = "Extend video scenes intelligently without complex manual tools."
            ),
            FeatureItem(
                title = "High-Quality Templates",
                description = "Start quickly with ready-made templates designed to save creator time."
            )
        )
    }

    var promptText by remember { mutableStateOf("") }
    var statusMessage by remember { mutableStateOf("Ready for voice or chat edit command.") }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("AI Editing Pro Max", fontWeight = FontWeight.Bold) }
            )
        }
    ) { paddingValues ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(paddingValues)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Card(
                modifier = Modifier.fillMaxWidth()
            ) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = "Smart Workflow Assistant",
                        style = MaterialTheme.modules.titleMedium ?: MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        text = statusMessage,
                        style = MaterialTheme.typography.bodyMedium
                    )
                    OutlinedTextField(
                        value = promptText,
                        onValueChange = { promptText = it },
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text("Type edit instruction or voice note...") },
                        singleLine = true
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Button(
                            onClick = {
                                statusMessage = if (promptText.isBlank()) {
                                    "Voice mode active: Speak your edit command."
                                } else {
                                    "Applied command: \"${promptText.trim()}\""
                                }
                                promptText = ""
                            },
                            modifier = Modifier.weight(1f)
                        ) {
                            Text("Apply Edit")
                        }
                        OutlinedButton(
                            onClick = {
                                statusMessage = "Voice listening ready..."
                            }
                        ) {
                            Text("Voice")
                        }
                    }
                }
            }

            Text(
                text = "Core Features",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold
            )

            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(features) { feature ->
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Column(
                            modifier = Modifier.padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Text(
                                text = feature.title,
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.Bold
                            )
                            Text(
                                text = feature.description,
                                style = MaterialTheme.typography.bodySmall
                            )
                        }
                    }
                }
            }
        }
    }
}
