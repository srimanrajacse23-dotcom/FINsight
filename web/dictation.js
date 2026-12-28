// Only use browsers that support local-only recognition. Never install language
// packs, request remote recognition or automatically submit a transcript.
(() => {
  const Engine = window.SpeechRecognition || window.webkitSpeechRecognition;
  window.finCanDictate = Boolean(Engine && 'processLocally' in Engine.prototype &&
    Engine.available && document.featurePolicy?.allowsFeature('microphone'));
  window.finDictate = async () => {
    if (!window.finCanDictate) return '';
    const lang = navigator.language;
    if (await Engine.available({langs:[lang], processLocally:true}) !== 'available') return '';
    return new Promise(resolve => {
      const recognition = new Engine();
      recognition.lang = lang;
      recognition.processLocally = true;
      if (!recognition.processLocally) return resolve('');
      const timer = setTimeout(() => { recognition.abort(); resolve(''); }, 12000);
      recognition.onresult = e => resolve(e.results[0][0].transcript);
      recognition.onerror = () => resolve('');
      recognition.onend = () => { clearTimeout(timer); resolve(''); };
      recognition.start();
    });
  };
})();
