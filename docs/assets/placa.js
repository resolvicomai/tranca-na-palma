"use strict";
(() => {
  const byId = id => document.getElementById(id);
  const frame = byId("lupa");
  const rotor = byId("giro");
  const turn = byId("virar");
  const compare = byId("comparar");
  const frontText = "Frente. Com o USB-C pra baixo, o microfone fica no alto à direita, junto da marca MIC.";
  const backText = "Verso. Com o USB-C pra baixo, RESET fica à esquerda do conector e BOOT à direita.";
  let back = false;
  let sideBySide = false;
  let motion = null;
  function resetView() {
    motion?.cancel();
    motion = null;
    back = sideBySide = false;
    rotor.style.transform = "";
    byId("mesa").classList.remove("dupla");
    compare.setAttribute("aria-pressed", "false");
    byId("posicao").textContent = frontText;
    turn.textContent = "Girar a placa";
    turn.disabled = false;
  }
  byId("abrir-lupa").hidden = false;
  byId("abrir-lupa").addEventListener("click", () => {resetView(); frame.showModal();});
  byId("fechar-lupa").addEventListener("click", () => frame.close());
  frame.addEventListener("close", resetView);
  turn.addEventListener("click", () => {
    if (motion) {
      if (motion.playState === "paused") {motion.play(); turn.textContent = "Pausar giro";}
      else {motion.pause(); turn.textContent = "Continuar giro";}
      return;
    }
    const start = back ? 180 : 0, end = back ? 0 : 180;
    const reduced = window.matchMedia("(prefers-reduced-motion: reduce)").matches;
    motion = rotor.animate([{transform:"rotateY(" + start + "deg)"},{transform:"rotateY(" + end + "deg)"}], {duration:reduced ? 1 : 1600, easing:"ease-in-out"});
    turn.textContent = "Pausar giro";
    motion.onfinish = () => {
      rotor.style.transform = "rotateY(" + end + "deg)";
      back = !back; motion = null;
      byId("posicao").textContent = back ? backText : frontText;
      turn.textContent = back ? "Girar para a frente" : "Repetir giro";
    };
  });
  compare.addEventListener("click", () => {
    if (sideBySide) {resetView(); return;}
    motion?.cancel(); motion = null; sideBySide = true;
    byId("mesa").classList.add("dupla"); compare.setAttribute("aria-pressed","true");
    turn.disabled = true; turn.textContent = "Girar a placa";
    byId("posicao").textContent = "Frente à esquerda e verso à direita. A entrada USB-C fica embaixo nas duas vistas.";
  });
})();
