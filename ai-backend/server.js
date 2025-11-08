require('dotenv').config();
const express = require('express');
// const fetch = require('node-fetch');
const cors = require('cors');

const app = express();
app.use(cors());
app.use(express.json());

const OPENAI_API_KEY = process.env.OPENAI_API_KEY;

// Función para llamar a OpenAI ChatGPT
async function callOpenAIChat(prompt) {
  const r = await fetch('https://api.openai.com/v1/chat/completions', {
    method: 'POST',
    headers: {
      'Content-Type': 'application/json',
      'Authorization': `Bearer ${OPENAI_API_KEY}`,
    },
    body: JSON.stringify({
      model: 'gpt-4o-mini',
      messages: [
        { role: 'system', content: 'Eres un asistente especializado en salud postural y ergonomía. Responde de forma clara y breve.' },
        { role: 'user', content: prompt }
      ],
      max_tokens: 300,
    }),
  });

  if (!r.ok) {
    const text = await r.text();
    throw new Error(`OpenAI Error: ${r.status} ${text}`);
  }

  const data = await r.json();
  return data.choices[0].message.content;
}

// Endpoint del chatbot
app.post('/api/ai/chat', async (req, res) => {
  try {
    const mensaje = req.body.mensaje;
    const respuesta = await callOpenAIChat(mensaje);
    res.json({ respuesta });
  } catch (err) {
    console.error(err);
    res.status(500).json({ respuesta: 'Error interno: ' + err.message });
  }
});

// Endpoint de recomendaciones
app.post('/api/ai/recomendaciones', async (req, res) => {
  try {
    const contexto = req.body.contexto;
    const prompt = `El usuario describe: ${contexto}. Da recomendaciones para mejorar la postura y reducir molestias musculares.`;
    const texto = await callOpenAIChat(prompt);
    res.json({ texto });
  } catch (err) {
    console.error(err);
    res.status(500).json({ texto: 'Error interno: ' + err.message });
  }
});

const PORT = process.env.PORT || 3000;
app.listen(PORT, () => console.log(`🤖 Servidor AI escuchando en http://localhost:${PORT}`));
