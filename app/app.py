from flask import Flask, jsonify
import os
import socket

app = Flask(__name__)

APP_SERVICE_NAME = os.environ.get("APP_SERVICE_NAME", "AppService-Unknown")
REGION          = os.environ.get("REGION", "Unknown")
INSTANCE_NUMBER = os.environ.get("INSTANCE_NUMBER", "1")
VERSION         = "1.0.0"

@app.route("/")
def home():
    hostname = socket.gethostname()
    colors   = ["#0078d4", "#00b294", "#d4380d", "#722ed1"]
    color    = colors[(int(INSTANCE_NUMBER) - 1) % len(colors)]

    html = f"""
    <!DOCTYPE html>
    <html lang="en">
    <head>
        <meta charset="UTF-8">
        <meta name="viewport" content="width=device-width, initial-scale=1.0">
        <title>Azure Front Door Demo - {APP_SERVICE_NAME}</title>
        <style>
            * {{ box-sizing: border-box; margin: 0; padding: 0; }}
            body {{
                font-family: 'Segoe UI', Arial, sans-serif;
                min-height: 100vh;
                display: flex;
                align-items: center;
                justify-content: center;
                background: linear-gradient(135deg, {color}dd, {color}88);
                color: white;
            }}
            .card {{
                background: rgba(255,255,255,0.12);
                backdrop-filter: blur(12px);
                border-radius: 20px;
                padding: 50px 40px;
                text-align: center;
                box-shadow: 0 8px 40px rgba(0,0,0,0.3);
                max-width: 520px;
                width: 90%;
                border: 1px solid rgba(255,255,255,0.2);
            }}
            .instance-badge {{
                background: rgba(255,255,255,0.25);
                border-radius: 50px;
                padding: 8px 24px;
                font-size: 13px;
                font-weight: 600;
                letter-spacing: 1px;
                text-transform: uppercase;
                display: inline-block;
                margin-bottom: 24px;
            }}
            h1 {{ font-size: 2.2em; margin-bottom: 8px; font-weight: 700; }}
            .subtitle {{ opacity: 0.8; margin-bottom: 32px; font-size: 1em; }}
            .grid {{
                display: grid;
                grid-template-columns: 1fr 1fr;
                gap: 16px;
                margin-bottom: 32px;
            }}
            .info-box {{
                background: rgba(255,255,255,0.12);
                border-radius: 12px;
                padding: 16px;
                text-align: left;
            }}
            .info-label {{
                font-size: 10px;
                text-transform: uppercase;
                letter-spacing: 1.5px;
                opacity: 0.7;
                margin-bottom: 6px;
            }}
            .info-value {{ font-size: 15px; font-weight: 600; word-break: break-all; }}
            .btn {{
                display: inline-block;
                background: rgba(255,255,255,0.2);
                padding: 12px 28px;
                border-radius: 30px;
                text-decoration: none;
                color: white;
                font-weight: 600;
                font-size: 14px;
                border: 1px solid rgba(255,255,255,0.3);
                margin: 4px;
            }}
            .status-dot {{
                display: inline-block;
                width: 10px; height: 10px;
                background: #00ff88;
                border-radius: 50%;
                margin-right: 6px;
                animation: pulse 2s infinite;
            }}
            @keyframes pulse {{
                0%, 100% {{ opacity: 1; }}
                50% {{ opacity: 0.4; }}
            }}
        </style>
    </head>
    <body>
        <div class="card">
            <div class="instance-badge">🚀 Instance {INSTANCE_NUMBER}</div>
            <h1>{APP_SERVICE_NAME}</h1>
            <p class="subtitle">
                <span class="status-dot"></span>Served via Azure Front Door
            </p>
            <div class="grid">
                <div class="info-box">
                    <div class="info-label">App Service</div>
                    <div class="info-value">{APP_SERVICE_NAME}</div>
                </div>
                <div class="info-box">
                    <div class="info-label">Region</div>
                    <div class="info-value">{REGION}</div>
                </div>
                <div class="info-box">
                    <div class="info-label">Instance</div>
                    <div class="info-value">#{INSTANCE_NUMBER}</div>
                </div>
                <div class="info-box">
                    <div class="info-label">Version</div>
                    <div class="info-value">{VERSION}</div>
                </div>
                <div class="info-box" style="grid-column: span 2;">
                    <div class="info-label">Hostname</div>
                    <div class="info-value">{hostname}</div>
                </div>
            </div>
            <a class="btn" href="/health">🩺 Health Check</a>
            <a class="btn" href="/info">ℹ️ App Info</a>
        </div>
    </body>
    </html>
    """
    return html

@app.route("/health")
def health():
    return jsonify({
        "status"      : "healthy",
        "app_service" : APP_SERVICE_NAME,
        "region"      : REGION,
        "instance"    : INSTANCE_NUMBER,
        "version"     : VERSION,
        "hostname"    : socket.gethostname()
    }), 200

@app.route("/info")
def info():
    return jsonify({
        "app_service" : APP_SERVICE_NAME,
        "region"      : REGION,
        "instance"    : INSTANCE_NUMBER,
        "version"     : VERSION,
        "hostname"    : socket.gethostname(),
        "python"      : os.sys.version,
    }), 200

if __name__ == "__main__":
    app.run(host="0.0.0.0", port=8000, debug=False)
