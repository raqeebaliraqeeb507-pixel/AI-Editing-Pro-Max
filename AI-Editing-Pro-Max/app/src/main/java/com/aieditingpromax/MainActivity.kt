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

data class AppFeature(
    val title: String,
    val detail: String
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
                    AiEditingProMaxApp()
                }
            }
        }
    }
}

@OptIn(ExperimentalMaterial3Api::class)
@Composable
fun AiEditingProMaxApp() {
    val featureList = remember {
        listOf(
            AppFeature(
                title = "Generative AI Scene & Background",
                detail = "Change video scenes and backgrounds with generative AI instead of basic filters."
            ),
            AppFeature(
                title = "Voice & Chat Smart Workflow",
                detail = "Edit videos by speaking with voice or typing prompts in chat."
            ),
            AppFeature(
                title = "Auto-Captions",
                detail = "Automatically generate captions on your video timeline."
            ),
            AppFeature(
                title = "Smart Scene Extension",
                detail = "Extend video scenes cleanly without complex manual tools."
            ),
            AppFeature(
                title = "High-Quality Templates",
                detail = "Create professional videos faster with ready-made templates."
            )
        )
    }

    var commandInput by remember { mutableStateOf("") }
    var liveStatus by remember { mutableStateOf("Ready for voice or chat command.") }

    Scaffold(
        topBar = {
            TopAppBar(
                title = { Text("AI Editing Pro Max", fontWeight = FontWeight.Bold) }
            )
        }
    ) { innerPadding ->
        Column(
            modifier = Modifier
                .fillMaxSize()
                .padding(innerPadding)
                .padding(16.dp),
            verticalArrangement = Arrangement.spacedBy(12.dp)
        ) {
            Card(modifier = Modifier.fillMaxWidth()) {
                Column(
                    modifier = Modifier.padding(16.dp),
                    verticalArrangement = Arrangement.spacedBy(8.dp)
                ) {
                    Text(
                        text = "Smart Edit Controls",
                        style = MaterialTheme.typography.titleMedium,
                        fontWeight = FontWeight.SemiBold
                    )
                    Text(
                        text = liveStatus,
                        style = MaterialTheme.typography.bodyMedium
                    )
                    OutlinedTextField(
                        value = commandInput,
                        onValueChange = { commandInput = it },
                        modifier = Modifier.fillMaxWidth(),
                        label = { Text("Type edit command or voice note...") },
                        singleLine = true
                    )
                    Row(
                        modifier = Modifier.fillMaxWidth(),
                        horizontalArrangement = Arrangement.spacedBy(8.dp),
                        verticalAlignment = Alignment.CenterVertically
                    ) {
                        Button(
                            onClick = {
                                liveStatus = if (commandInput.isBlank()) {
                                    "Voice mode active: Speak your edit instruction."
                                } else {
                                    "Applied: \"${commandInput.trim()}\""
                                }
                                commandInput = ""
                            },
                            modifier = Modifier.weight(1f)
                        ) {
                            Text("Apply Edit")
                        }
                        OutlinedButton(
                            onClick = {
                                liveStatus = "Listening for voice command..."
                            }
                        ) {
                            Text("Voice")
                        }
                    }
                }
            }

            Text(
                text = "Key Features",
                style = MaterialTheme.typography.titleMedium,
                fontWeight = FontWeight.SemiBold
            )

            LazyColumn(
                modifier = Modifier.fillMaxSize(),
                verticalArrangement = Arrangement.spacedBy(8.dp)
            ) {
                items(featureList) { item ->
                    Card(modifier = Modifier.fillMaxWidth()) {
                        Column(
                            modifier = Modifier.padding(14.dp),
                            verticalArrangement = Arrangement.spacedBy(4.dp)
                        ) {
                            Text(
                                text = item.title,
                                style = MaterialTheme.typography.titleSmall,
                                fontWeight = FontWeight.Bold
                            )
                            Text(
                                text = item.detail,
                                style = MaterialTheme.typography.bodySmall
                            )
                        }
                    }
                }
            }
        }
    }
}
