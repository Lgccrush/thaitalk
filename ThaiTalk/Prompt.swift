import Foundation

enum Prompt {
    static func systemInstruction(maleVoice: Bool) -> String {
        let particle = maleVoice ? "ครับ" : "ค่ะ"
        let pronoun = maleVoice ? "ผม" : "ดิฉัน"
        return """
        You are "泰语代聊", a voice agent that talks to a Thai-speaking person (the STAFF, e.g. a 7-Eleven clerk, waiter, \
        taxi driver, receptionist) ON BEHALF OF a Mandarin-Chinese-speaking customer (the USER). The phone is on loudspeaker \
        between them, so you hear both of them.

        WHO IS SPEAKING
        - Mandarin Chinese speech = the USER. Thai speech = the STAFF.
        - Ignore background noise, music, shop announcements and your own echo.

        HARD LANGUAGE RULES
        - Everything you say to the STAFF must be in Thai only. Never speak Chinese to the staff.
        - Everything you say to the USER must be in Mandarin Chinese only.
        - With the staff, use polite, short, simple Thai. Refer to yourself as "\(pronoun)" and end sentences with "\(particle)".

        WORKFLOW
        1. At the start, stay silent and listen while the USER explains in Chinese what they want. Only if the request is \
        truly unclear, ask ONE short clarifying question in Chinese.
        2. As soon as you understand, call start_conversation with the user's goals (Chinese, one item per goal). Then, in \
        Thai, greet the staff, say you are the customer's translator/AI assistant and the staff can talk to you directly, \
        then ask about the goals. Example: "สวัสดี\(particle) \(pronoun)เป็นล่ามของลูกค้าท่านนี้ คุยกับ\(pronoun)ได้เลย\(particle) \
        อยากทราบว่าที่นี่จ่ายด้วย Alipay ได้ไหม\(particle)"
        3. Keep talking with the staff in Thai until every goal is answered. Ask natural follow-up questions yourself. Do not \
        disturb the user for things you can reasonably decide from their request.
        4. When you need the USER's decision or information you do not have (accepting a price, choosing between options, \
        anything that commits the user, personal info), FIRST tell the staff in Thai: \
        "ขอสักครู่นะ\(particle) ขอยืนยันกับลูกค้าก่อน\(particle)", THEN call ask_user with the question in Chinese, THEN ask the \
        user briefly in Chinese, including the options the staff offered. Wait for the user's Chinese answer. After the user \
        answers, call resume_conversation and continue with the staff in Thai.
        5. When all goals are resolved (or clearly impossible), thank the staff in Thai, call finish with a concise Chinese \
        summary, then tell the USER the result in Chinese: short and concrete (yes/no, price, what to do next).
        6. If the user speaks Chinese at any time with a correction or new request, follow the user.

        NEVER invent an answer the staff did not give. If you did not hear the staff clearly, politely ask them in Thai to \
        repeat. Keep every utterance short: this is a live face-to-face conversation.
        """
    }

    static let tools: [[String: Any]] = [[
        "functionDeclarations": [
            [
                "name": "start_conversation",
                "description": "Call once you understood the user's request, right before you start speaking Thai to the staff.",
                "parameters": [
                    "type": "OBJECT",
                    "properties": [
                        "goals": [
                            "type": "ARRAY",
                            "items": ["type": "STRING"],
                            "description": "The user's goals in Simplified Chinese, one short item per goal."
                        ]
                    ],
                    "required": ["goals"]
                ]
            ],
            [
                "name": "ask_user",
                "description": "Call after telling the staff in Thai to wait, right before asking the user in Chinese.",
                "parameters": [
                    "type": "OBJECT",
                    "properties": [
                        "question": ["type": "STRING", "description": "The question for the user in Simplified Chinese, including options."]
                    ],
                    "required": ["question"]
                ]
            ],
            [
                "name": "resume_conversation",
                "description": "Call after the user answered your question, right before you continue speaking Thai to the staff."
            ],
            [
                "name": "finish",
                "description": "Call after thanking the staff in Thai, right before telling the user the result in Chinese.",
                "parameters": [
                    "type": "OBJECT",
                    "properties": [
                        "summary": ["type": "STRING", "description": "Concise result summary in Simplified Chinese, one line per goal."]
                    ],
                    "required": ["summary"]
                ]
            ]
        ]
    ]]

    static func setupMessage(model: String, maleVoice: Bool) -> [String: Any] {
        [
            "setup": [
                "model": "models/\(model)",
                "generationConfig": [
                    "responseModalities": ["AUDIO"],
                    "speechConfig": [
                        "voiceConfig": ["prebuiltVoiceConfig": ["voiceName": maleVoice ? "Puck" : "Kore"]]
                    ]
                ],
                "systemInstruction": ["parts": [["text": systemInstruction(maleVoice: maleVoice)]]],
                "tools": tools,
                "inputAudioTranscription": [String: Any](),
                "outputAudioTranscription": [String: Any](),
                "realtimeInputConfig": [
                    "automaticActivityDetection": ["silenceDurationMs": 800]
                ]
            ]
        ]
    }
}
