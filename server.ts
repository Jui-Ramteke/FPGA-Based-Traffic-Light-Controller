import express from "express";
import path from "path";
import { createServer as createViteServer } from "vite";
import { GoogleGenAI, Type } from "@google/genai";
import dotenv from "dotenv";

dotenv.config();

const app = express();
app.use(express.json());

const PORT = 3000;

// Initialize Google GenAI client safely at request-time or with runtime fallback checks
let aiClient: GoogleGenAI | null = null;
function getGenAI() {
  if (!aiClient) {
    const key = process.env.GEMINI_API_KEY;
    if (!key) {
      console.warn("WARNING: GEMINI_API_KEY is not defined. AI Mentor features will run in offline demo mode.");
      return null;
    }
    aiClient = new GoogleGenAI({
      apiKey: key,
      httpOptions: {
        headers: {
          "User-Agent": "aistudio-build",
        }
      }
    });
  }
  return aiClient;
}

// REST API for the AI VLSI Mentor
app.post("/api/mentor", async (req, res) => {
  try {
    const { message, codeContext, type } = req.body;
    
    const ai = getGenAI();
    if (!ai) {
      return res.json({
        text: `### 🔴 System Alert: Offline/Demo Mode
The Gemini API key is not configured in the environment. Under normal circumstances, AI Studio injects this automatically.

Here is a mock response demonstrating how the mentor advises on this topic:

**Design recommendation**:
Your Verilog traffic light controller can be upgraded with a *parameterizable debounce duration* for the pedestrian request button:
\`\`\`verilog
parameter DEBOUNCE_MS = 20;
\`\`\`
To implement low-power timing, always generate a single-cycle clock-enable (\`clk_en\`) rather than dividing the output clock frequency path \`div_clk <= ~div_clk\`. Dividing clock outputs causes clock-skew in large designs and breaks synchronous static timing analysis (STA). Is there a specific FSM state or synthesis step you want to discuss?`
      });
    }

    let prompt = "";
    if (type === "explain_code") {
      prompt = `You are an expert VLSI design engineer, FPGA developer, and digital design mentor. 
Review the following Verilog code of a parameterizable Traffic Light Controller:
\`\`\`verilog
${codeContext}
\`\`\`
Provide a high-quality, professional, and clear architectural explanation of this code, focusing on:
1. Low-Power Clock division approach (\`clk_enable\`).
2. Input synchronization and debounce structures to handle metastability of the pedestrian and vehicle sensor buttons.
3. FSM structure (States, Next State Logic, State Registers, and State Output assignments).
4. Synthesis friendliness (FMax timing optimization, lack of clock-skews, resource usage counts).
Explain clearly, logically, with professional VLSI engineering vocabulary. Please do not use empty hype. Use markdown formatting.`;
    } else if (type === "generate_alternative") {
      prompt = `You are a high-end Digital Design Engineer. 
The user wants to generate an alternative variation of the traffic light controller.
Current code:
\`\`\`verilog
${codeContext}
\`\`\`
Please suggest or write optimized Verilog RTL snippets for:
1. Adding a separate Turn Light (Left Turn Green delay phase) for North-South lanes.
2. Or a fault-tolerant safety system that forces ALL-RED if illegal state conflicts occur.
3. Be clean, syntactically correct, and standard synthesizeable Verilog code with explanatory comments. Use markdown.`;
    } else {
      prompt = `You are an expert VLSI design engineer and FPGA mentor supporting a engineering student building a courses project on "FPGA-Based Traffic Light Controller".
Answer the following questions about VLSI design, FSM design, physical design, constraints (.xdc/.pcf), simulation (Icarus Verilog, GTKWave, Verilator), synthesis (Yosys, AMD Vivado, Intel Quartus Prime), or lab testing.

User's message: "${message}"

Context code:
\`\`\`verilog
${codeContext}
\`\`\`

Give a solid engineering response. Structure with bullet points. Suggest best practices. Keep it precise, professional, and directly actionable. Use markdown.`;
    }

    const response = await ai.models.generateContent({
      model: "gemini-3.5-flash",
      contents: prompt,
      config: {
        systemInstruction: "You are an expert Digital Design Mentor & VLSI Engineer with deep experience in Verilog/SystemVerilog RTL, FPGA development (Artix-7, iCE40, Cyclone V), testbench verification, and logic synthesis.",
        temperature: 0.7,
      }
    });

    res.json({ text: response.text });
  } catch (error: any) {
    console.error("Gemini API Error:", error);
    res.status(500).json({ error: "Failed to query AI Mentor", details: error.message });
  }
});

// Mount Vite middleware for development or serve built assets in production
async function setupServer() {
  if (process.env.NODE_ENV !== "production") {
    const vite = await createViteServer({
      server: { middlewareMode: true },
      appType: "spa",
    });
    app.use(vite.middlewares);
  } else {
    const distPath = path.join(process.cwd(), "dist");
    app.use(express.static(distPath));
    app.get("*", (req, res) => {
      res.sendFile(path.join(distPath, "index.html"));
    });
  }

  app.listen(PORT, "0.0.0.0", () => {
    console.log(`Server running on http://0.0.0.0:${PORT}`);
  });
}

setupServer();
