var chatArea = document.getElementById('chatArea');
var promptInput = document.getElementById('promptInput');
var sendBtn = document.getElementById('sendBtn');
var modelNameEl = document.getElementById('modelName');
var modelStatusEl = document.getElementById('modelStatus');
var responseTimeEl = document.getElementById('responseTime');
var httpStatusEl = document.getElementById('httpStatus');

function checkHealth() {
  fetch('/health')
    .then(function(r) { return r.json(); })
    .then(function(data) {
      modelNameEl.textContent = data.model || '-';
      if (data.model_ready) {
        modelStatusEl.textContent = 'ready';
        modelStatusEl.className = 'badge badge-ready';
      } else {
        modelStatusEl.textContent = 'loading model';
        modelStatusEl.className = 'badge badge-loading';
        setTimeout(checkHealth, 10000);
      }
    })
    .catch(function() {
      modelStatusEl.textContent = 'error';
      modelStatusEl.className = 'badge badge-error';
      setTimeout(checkHealth, 15000);
    });
}

function addMessage(text, type) {
  var div = document.createElement('div');
  div.className = 'message ' + type + '-message';
  div.textContent = text;
  chatArea.appendChild(div);
  chatArea.scrollTop = chatArea.scrollHeight;
}

function sendMessage(e) {
  e.preventDefault();
  var message = promptInput.value.trim();
  if (!message) return false;

  addMessage(message, 'user');
  promptInput.value = '';
  sendBtn.disabled = true;
  sendBtn.textContent = 'Sending...';
  responseTimeEl.textContent = '...';
  httpStatusEl.textContent = '...';

  fetch('/api/chat', {
    method: 'POST',
    headers: { 'Content-Type': 'application/json' },
    body: JSON.stringify({ message: message })
  })
    .then(function(r) {
      httpStatusEl.textContent = r.status;
      if (r.status === 403) {
        return r.text().then(function(t) {
          addMessage('Request blocked by WAF: ' + t.substring(0, 200), 'error');
          return null;
        });
      }
      return r.json();
    })
    .then(function(data) {
      if (!data) return;
      if (data.error) {
        addMessage('Error: ' + data.error, 'error');
      } else {
        addMessage(data.response, 'bot');
        responseTimeEl.textContent = data.response_time_ms + 'ms';
      }
    })
    .catch(function(err) {
      addMessage('Request failed: ' + err.message, 'error');
      httpStatusEl.textContent = 'error';
    })
    .finally(function() {
      sendBtn.disabled = false;
      sendBtn.textContent = 'Send';
    });

  return false;
}

function clearChat() {
  chatArea.innerHTML = '<div class="message system-message"><p>Conversation cleared. Ready for new prompts.</p></div>';
  responseTimeEl.textContent = '-';
  httpStatusEl.textContent = '-';
}

promptInput.addEventListener('keydown', function(e) {
  if (e.key === 'Enter' && !e.shiftKey) {
    e.preventDefault();
    document.getElementById('chatForm').dispatchEvent(new Event('submit'));
  }
});

checkHealth();
