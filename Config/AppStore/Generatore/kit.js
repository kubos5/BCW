// La luce della landing page (BCW-lp, assets/js/light.js), disegnata una volta sola e a piena risoluzione.
const VERTEX = 'attribute vec2 p; void main() { gl_Position = vec4(p, 0., 1.); }';
const FRAGMENT = `
precision highp float;
uniform vec2 size; uniform float time, scroll, power; uniform vec3 tint, base; uniform vec4 crop;
float bell(float x) { return exp(-x * x); }
float hash(vec2 p) { vec3 q = fract(vec3(p.xyx) * .1031); q += dot(q, q.yzx + 33.33); return fract((q.x + q.y) * q.z); }
void main() {
  vec2 uv = vec2(gl_FragCoord.x, size.y - gl_FragCoord.y) / size;
  uv = crop.xy + uv * crop.zw;
  float x = uv.x, y = uv.y, t = time * .12;
  vec3 color = base;
  vec2 c = uv - vec2(.47 + .03 * sin(t * .9), .40 + .12 * scroll);
  c = vec2(c.x * .94 + c.y * .34, c.y * .94 - c.x * .30);
  color -= vec3(.072, .062, .072) * exp(-(c.x * c.x * 5.5 + c.y * c.y * 17.));
  color -= vec3(.030, .026, .030) * exp(-(pow(x - .68, 2.) * 7. + pow(y - .86, 2.) * 22.));
  float curve = .47 + .55 * x - .62 * x * x + .10 * x * x * x
    + .022 * sin(x * 3.1 + t * 1.7) + .016 * sin(x * 5.3 - t * 1.1) - scroll * (.30 - .42 * x);
  float above = .112 - .015 * x + .012 * sin(t + x * 4.);
  float below = .098 + .035 * x;
  float d = y - curve;
  float beam = bell(d / (d < 0. ? above : below));
  float fade = mix(1., .0, smoothstep(.0, 1.02, x));
  fade = pow(fade, .82) * (.93 + .07 * sin(t * 1.3 - x * 2.));
  color += tint * beam * fade * .74 * power;
  color += tint * bell((d - .13) / .20) * fade * .15 * power;
  vec2 a = uv - vec2(.77 + .03 * cos(t * .8), .21 + .02 * sin(t * 1.1) + .25 * scroll);
  float arch = exp(-(a.x * a.x * 24. + a.y * a.y * 15.));
  vec2 b = uv - vec2(.59 + .02 * sin(t), .07 - .2 * scroll);
  arch += .75 * exp(-(b.x * b.x * 16. + b.y * b.y * 40.));
  color += tint * arch * .19 * power;
  color += (hash(gl_FragCoord.xy) + hash(gl_FragCoord.xy + 71.7) - 1.) / 255.;
  gl_FragColor = vec4(color, 1.);
}`;
export const VIOLET = [0.49, 0.5, 0.62];
export function light(canvas, { tint = VIOLET, base = [.118, .102, .125], time = 0, scroll = 0, power = 1, crop = [0, 0, 1, 1] } = {}) {
  const gl = canvas.getContext('webgl', { alpha: false, antialias: false, preserveDrawingBuffer: true });
  const box = canvas.getBoundingClientRect();
  canvas.width = Math.round(box.width * devicePixelRatio); canvas.height = Math.round(box.height * devicePixelRatio);
  gl.viewport(0, 0, canvas.width, canvas.height);
  const program = gl.createProgram();
  for (const [type, source] of [[gl.VERTEX_SHADER, VERTEX], [gl.FRAGMENT_SHADER, FRAGMENT]]) {
    const shader = gl.createShader(type); gl.shaderSource(shader, source); gl.compileShader(shader); gl.attachShader(program, shader);
  }
  gl.bindAttribLocation(program, 0, 'p'); gl.linkProgram(program); gl.useProgram(program);
  if (!gl.getProgramParameter(program, gl.LINK_STATUS)) throw new Error(gl.getProgramInfoLog(program));
  gl.bindBuffer(gl.ARRAY_BUFFER, gl.createBuffer());
  gl.bufferData(gl.ARRAY_BUFFER, new Float32Array([-1, -1, 3, -1, -1, 3]), gl.STATIC_DRAW);
  gl.enableVertexAttribArray(0); gl.vertexAttribPointer(0, 2, gl.FLOAT, false, 0, 0);
  const u = (n) => gl.getUniformLocation(program, n);
  gl.uniform2f(u('size'), canvas.width, canvas.height); gl.uniform1f(u('time'), time); gl.uniform1f(u('scroll'), scroll);
  gl.uniform1f(u('power'), power); gl.uniform3fv(u('tint'), tint); gl.uniform3fv(u('base'), base); gl.uniform4fv(u('crop'), crop);
  gl.drawArrays(gl.TRIANGLES, 0, 3); gl.finish();
}
/** L'onda della lezione in corso, piena fino a `at` (0–1). */
export function wave(svg, at) {
  const { width: w } = svg.getBoundingClientRect(); const h = 24, period = 38, amp = 6, end = w * at;
  let d = '';
  for (let x = 3; x <= end; x += 1.5) d += `${d ? 'L' : 'M'}${x.toFixed(1)} ${(h / 2 - amp * Math.sin((x - 3) / period * Math.PI * 2)).toFixed(2)}`;
  svg.setAttribute('viewBox', `0 0 ${w} ${h}`);
  svg.innerHTML = `<path d="M${end + 14} ${h / 2}H${w - 3}" stroke="rgb(255 255 255 / .2)"/><path d="${d}" stroke="var(--button)"/>`;
  svg.setAttribute('fill', 'none'); svg.setAttribute('stroke-width', 6); svg.setAttribute('stroke-linecap', 'round');
}
