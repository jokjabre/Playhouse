import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import {
  applyAtlasRectToGeometry,
  type AtlasUvRect,
  createBoosterChevronTexture,
  createOrangeTrackTexture,
  createTrackBumpTexture,
  createTrackDecalAtlas,
  paintOrangeTrackTexture,
} from '../textures';

export interface TrackVisualParams {
  trackColorHex: string;
  trackOpacity: number;
  reflectionStrength: number;
  fogColor?: THREE.Color;
}

export interface SharedTrackAssets {
  trackBumpTex: THREE.CanvasTexture;
  trackOpaqueMat: THREE.Material;
  trackClearMat: THREE.Material;
  loopFloorOpaqueMat: THREE.Material;
  loopFloorClearMat: THREE.Material;
  railOpaqueMat: THREE.Material;
  railClearMat: THREE.Material;
  loopRailOpaqueMat: THREE.Material;
  loopRailClearMat: THREE.Material;
  trackMat: THREE.Material;
  loopFloorMat: THREE.Material;
  railMat: THREE.Material;
  loopRailMat: THREE.Material;
  railRimMat: THREE.MeshStandardMaterial;
  clipMat: THREE.MeshStandardMaterial;
  clipGeo: THREE.BoxGeometry;
  boosterHousingMat: THREE.MeshStandardMaterial;
  boosterTrimMat: THREE.MeshStandardMaterial;
  rollerMat: THREE.MeshStandardMaterial;
  boostGlowMat: THREE.MeshStandardMaterial;
  podGeo: THREE.BoxGeometry;
  boosterFrameGeo: THREE.BufferGeometry;
  wheelGeo: THREE.CylinderGeometry;
  glowStripGeo: THREE.BoxGeometry;
  clampMat: THREE.MeshStandardMaterial;
  clampAccentMat: THREE.MeshStandardMaterial;
  footGeo: THREE.CylinderGeometry;
  pierMat: THREE.MeshStandardMaterial;
  collarMat: THREE.MeshStandardMaterial;
  foamRingMat: THREE.MeshBasicMaterial;
  foamRingGeo: THREE.RingGeometry;
  capGeo: THREE.CylinderGeometry;
  pierColGeo: THREE.CylinderGeometry;
  boosterPadTex: THREE.CanvasTexture;
  boosterPadMat: THREE.MeshBasicMaterial;
  boosterPadGeo: THREE.PlaneGeometry;
  jumpLipMat: THREE.MeshStandardMaterial;
  jumpLipGeo: THREE.PlaneGeometry;
  checkeredMat: THREE.MeshStandardMaterial;
  checkeredUvRect: AtlasUvRect;
  jumpBeaconMat: THREE.MeshStandardMaterial;
  jumpBeaconGeo: THREE.BoxGeometry;
  applyVisuals: (params: TrackVisualParams) => void;
  dispose: () => void;
}

/**
 * Lean single-pass custom plastic shader for TV / low-power tiers:
 * computes hemisphere + coastal sun diffuse + crisp Blinn-Phong plastic highlight +
 * Fresnel rim + baked vertex AO + linear fog at a fraction of PBR fragment instructions.
 */
function createLightweightPlasticMaterial(params: {
  colorHex: number;
  map?: THREE.Texture;
  transparent: boolean;
  opacity: number;
  side: THREE.Side;
  fresnelBoost?: number;
}): THREE.ShaderMaterial {
  const hasMap = Boolean(params.map);
  return new THREE.ShaderMaterial({
    uniforms: {
      uColor: { value: new THREE.Color(params.colorHex) },
      uMap: { value: params.map ?? null },
      uSunDir: { value: new THREE.Vector3(68, 105, 54).normalize() },
      uFogColor: { value: new THREE.Color(0xdaf0ff) },
      uFogNear: { value: 210.0 },
      uFogFar: { value: 760.0 },
      uOpacity: { value: params.opacity },
      uFresnelBoost: { value: params.fresnelBoost ?? (params.transparent ? 0.34 : 0.08) },
    },
    defines: hasMap ? { USE_TRACK_MAP: 1 } : {},
    vertexShader: `
      varying vec2 vUv;
      varying vec3 vNormalW;
      varying vec3 vWorldPos;
      varying vec3 vAoColor;
      varying float vFogDepth;
      void main() {
        vUv = uv;
        vAoColor = color;
        vec4 worldPos = modelMatrix * vec4(position, 1.0);
        vWorldPos = worldPos.xyz;
        vNormalW = normalize(mat3(modelMatrix) * normal);
        vec4 mvPos = viewMatrix * worldPos;
        vFogDepth = -mvPos.z;
        gl_Position = projectionMatrix * mvPos;
      }
    `,
    fragmentShader: `
      uniform vec3 uColor;
      #ifdef USE_TRACK_MAP
      uniform sampler2D uMap;
      #endif
      uniform vec3 uSunDir;
      uniform vec3 uFogColor;
      uniform float uFogNear;
      uniform float uFogFar;
      uniform float uOpacity;
      uniform float uFresnelBoost;
      varying vec2 vUv;
      varying vec3 vNormalW;
      varying vec3 vWorldPos;
      varying vec3 vAoColor;
      varying float vFogDepth;

      void main() {
        vec3 base = uColor;
        #ifdef USE_TRACK_MAP
          base *= texture2D(uMap, vUv).rgb;
        #endif
        vec3 N = normalize(gl_FrontFacing ? vNormalW : -vNormalW);
        vec3 V = normalize(cameraPosition - vWorldPos);
        float ndotl = max(dot(N, uSunDir), 0.0);
        float hemi = 0.5 + 0.5 * N.y;
        vec3 ambient = mix(vec3(0.32, 0.44, 0.50), vec3(0.76, 0.88, 0.96), hemi) * 0.62;
        vec3 diffuse = vec3(1.0, 0.96, 0.89) * ndotl * 0.78;
        vec3 H = normalize(uSunDir + V);
        float spec = pow(max(dot(N, H), 0.0), 18.0) * 0.14;
        float fresnel = pow(1.0 - max(dot(N, V), 0.0), 2.6);

        vec3 lit = base * (ambient + diffuse) * vAoColor + vec3(1.0, 0.96, 0.88) * (spec + fresnel * uFresnelBoost);
        float fogFactor = smoothstep(uFogNear, uFogFar, vFogDepth);
        lit = mix(lit, uFogColor, fogFactor);
        float alpha = clamp(uOpacity + fresnel * uFresnelBoost * 0.55, 0.0, 1.0);
        gl_FragColor = vec4(lit, alpha);
        #include <tonemapping_fragment>
        #include <colorspace_fragment>
      }
    `,
    vertexColors: true,
    transparent: params.transparent,
    depthWrite: !params.transparent,
    side: params.side,
  });
}

/**
 * Molded polycarbonate fake-refraction enhancement for clear track PBR materials
 * (desktop/medium only — tv-low uses the lean ShaderMaterial above):
 * combines view-angle Fresnel edge thickening, warm amber internal plastic absorption,
 * subtle chromatic rim highlight, and refracted coastal sky/ocean tint bleed.
 */
function enhanceClearPolycarbonate(
  mat: THREE.MeshStandardMaterial,
  edgeOpacityBoost = 0.28,
): THREE.MeshStandardMaterial {
  mat.customProgramCacheKey = () => `clear-polycarb-v3-${edgeOpacityBoost.toFixed(2)}`;
  mat.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace(
      '#include <tonemapping_fragment>',
      `
      vec3 polyN = normalize(vNormal) * (float(gl_FrontFacing) * 2.0 - 1.0);
      vec3 polyV = normalize(vViewPosition);
      float ndotvPoly = clamp(dot(polyN, polyV), 0.0, 1.0);
      float polyFresnel = pow(1.0 - ndotvPoly, 2.35);
      // Clean linear-space grazing rim & subtle edge thickening BEFORE tone mapping, sRGB, and fog
      vec3 edgeTint = gl_FragColor.rgb * polyFresnel * 0.28;
      vec3 rimSpec = vec3(0.95, 0.97, 1.0) * pow(polyFresnel, 2.1) * 0.09;
      gl_FragColor.rgb += edgeTint + rimSpec;
      gl_FragColor.a = clamp(gl_FragColor.a + polyFresnel * ${edgeOpacityBoost.toFixed(2)}, 0.0, 0.92);
      #include <tonemapping_fragment>
      `,
    );
  };
  return mat;
}

export function applyPlasticTransparency(
  mat: THREE.MeshStandardMaterial,
  transparent: boolean,
  clearOpacity: number,
  opaqueBumpMap?: THREE.Texture,
): void {
  const nextBump = opaqueBumpMap !== undefined ? (transparent ? null : opaqueBumpMap) : mat.bumpMap;
  const shaderChanged = mat.transparent !== transparent || mat.bumpMap !== nextBump;
  mat.transparent = transparent;
  mat.opacity = transparent ? clearOpacity : 1.0;
  mat.depthWrite = !transparent;
  mat.roughness = transparent ? 0.28 : 0.52;
  mat.envMapIntensity = transparent ? 0.55 : 0.45;
  if (opaqueBumpMap !== undefined) {
    mat.bumpMap = nextBump;
  }
  if (shaderChanged) {
    mat.needsUpdate = true;
  }
}

function buildBoosterFrameGeometry(hw: number): THREE.BufferGeometry {
  const stripeGeo = new THREE.BoxGeometry(0.98, 0.2, 2.8);
  const archGeo = new THREE.BoxGeometry(hw * 2 + 2.2, 0.24, 0.65);
  const postGeo = new THREE.BoxGeometry(0.24, 1.15, 0.32);

  const parts: THREE.BufferGeometry[] = [];
  for (const side of [-1, 1]) {
    const s = stripeGeo.toNonIndexed();
    s.translate(side * (hw + 0.6), 0.72, 0);
    parts.push(s);

    const p = postGeo.toNonIndexed();
    p.translate(side * (hw + 0.75), 1.15, 0);
    parts.push(p);
  }
  const a = archGeo.toNonIndexed();
  a.translate(0, 1.68, 0);
  parts.push(a);

  const merged = mergeGeometries(parts, false);
  stripeGeo.dispose();
  archGeo.dispose();
  postGeo.dispose();
  for (const p of parts) p.dispose();
  if (!merged) {
    throw new Error('Failed to merge booster frame geometry');
  }
  return merged;
}

export function createSharedTrackAssets(
  hw: number,
  lanes: number,
  maxAniso: number,
  transparentTrack: boolean,
  transparentLoops: boolean,
  transparentRails: boolean,
  lowDetail = false,
): SharedTrackAssets {
  const disposables: Array<{ dispose: () => void }> = [];
  const reg = <T extends { dispose: () => void }>(item: T): T => {
    disposables.push(item);
    return item;
  };

  const trackTex = reg(createOrangeTrackTexture(maxAniso, lanes));
  const trackBumpTex = reg(createTrackBumpTexture(maxAniso));

  // Pre-built opaque & clear material pairs eliminate runtime shader recompiles on live transparency toggles.
  // On tv-low (`lowDetail`), lean custom ShaderMaterials cut fragment ALU cost sharply while keeping baked AO + Fresnel highlights.
  const trackOpaqueMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xffffff,
          map: trackTex,
          transparent: false,
          opacity: 1.0,
          side: THREE.DoubleSide,
          fresnelBoost: 0.08,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xffffff,
          map: trackTex,
          bumpMap: trackBumpTex,
          bumpScale: 0.016,
          roughness: 0.5,
          metalness: 0.02,
          envMapIntensity: 0.45,
          vertexColors: true,
          transparent: false,
          opacity: 1.0,
          depthWrite: true,
          side: THREE.DoubleSide,
        }),
  );
  const trackClearMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xffffff,
          map: trackTex,
          transparent: true,
          opacity: 0.42,
          side: THREE.DoubleSide,
          fresnelBoost: 0.24,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xffffff,
            map: trackTex,
            emissive: 0xe87a3e,
            emissiveIntensity: 0.22,
            roughness: 0.3,
            metalness: 0.02,
            envMapIntensity: 0.5,
            vertexColors: true,
            transparent: true,
            opacity: 0.42,
            depthWrite: false,
            side: THREE.DoubleSide,
          }),
          0.28,
        ),
  );

  const loopFloorOpaqueMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xffffff,
          map: trackTex,
          transparent: false,
          opacity: 1.0,
          side: THREE.DoubleSide,
          fresnelBoost: 0.06,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xffffff,
          map: trackTex,
          roughness: 0.5,
          metalness: 0.02,
          envMapIntensity: 0.45,
          vertexColors: true,
          transparent: false,
          opacity: 1.0,
          depthWrite: true,
          side: THREE.DoubleSide,
        }),
  );
  const loopFloorClearMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xffffff,
          map: trackTex,
          transparent: true,
          opacity: 0.34,
          side: THREE.DoubleSide,
          fresnelBoost: 0.22,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xffffff,
            map: trackTex,
            emissive: 0xe87a3e,
            emissiveIntensity: 0.2,
            roughness: 0.3,
            metalness: 0.02,
            envMapIntensity: 0.5,
            vertexColors: true,
            transparent: true,
            opacity: 0.34,
            depthWrite: false,
            side: THREE.DoubleSide,
          }),
          0.24,
        ),
  );

  // Side guardrails / fences (FrontSide halves overdraw because inner & outer faces have outward normals)
  const railOpaqueMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xe46a28,
          transparent: false,
          opacity: 1.0,
          side: THREE.FrontSide,
          fresnelBoost: 0.05,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xe46a28,
          roughness: 0.5,
          metalness: 0.02,
          envMapIntensity: 0.45,
          vertexColors: true,
          transparent: false,
          opacity: 1.0,
          depthWrite: true,
          side: THREE.FrontSide,
        }),
  );
  const railClearMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xe46a28,
          transparent: true,
          opacity: 0.26,
          side: THREE.FrontSide,
          fresnelBoost: 0.2,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xe46a28,
            roughness: 0.28,
            metalness: 0.02,
            envMapIntensity: 0.55,
            vertexColors: true,
            transparent: true,
            opacity: 0.26,
            depthWrite: false,
            side: THREE.FrontSide,
          }),
          0.22,
        ),
  );

  const loopRailOpaqueMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xe87634,
          transparent: false,
          opacity: 1.0,
          side: THREE.FrontSide,
          fresnelBoost: 0.05,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xe87634,
          roughness: 0.5,
          metalness: 0.02,
          envMapIntensity: 0.45,
          vertexColors: true,
          transparent: false,
          opacity: 1.0,
          depthWrite: true,
          side: THREE.FrontSide,
        }),
  );
  const loopRailClearMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xe87634,
          transparent: true,
          opacity: 0.26,
          side: THREE.FrontSide,
          fresnelBoost: 0.2,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xe87634,
            roughness: 0.28,
            metalness: 0.02,
            envMapIntensity: 0.55,
            vertexColors: true,
            transparent: true,
            opacity: 0.26,
            depthWrite: false,
            side: THREE.FrontSide,
          }),
          0.22,
        ),
  );

  const trackMat = transparentTrack ? trackClearMat : trackOpaqueMat;
  const loopFloorMat = transparentLoops ? loopFloorClearMat : loopFloorOpaqueMat;
  const railMat = transparentRails ? railClearMat : railOpaqueMat;
  const loopRailMat = transparentLoops || transparentRails ? loopRailClearMat : loopRailOpaqueMat;

  // Crisp opaque top lip along both rail crests so track silhouette stays clean
  const railRimMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xdc5f1f,
      roughness: 0.48,
      metalness: 0.04,
      envMapIntensity: 0.45,
      vertexColors: true,
      side: THREE.FrontSide,
    }),
  );

  const clipMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x5c85bc, roughness: 0.54, metalness: 0.05, envMapIntensity: 0.45 }),
  );
  const clipGeo = reg(new THREE.BoxGeometry(hw * 2 + 0.36, 0.22, 0.56));

  const boosterHousingMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xd4a93d, roughness: 0.54, metalness: 0.08, envMapIntensity: 0.45 }),
  );
  const boosterTrimMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x1e2430, roughness: 0.64, metalness: 0.14, envMapIntensity: 0.4 }),
  );
  const rollerMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x3c83a6, roughness: 0.54, metalness: 0.1, envMapIntensity: 0.45 }),
  );
  const boostGlowMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0x7dd3fc,
      emissive: 0x0369a1,
      emissiveIntensity: 0.6,
      roughness: 0.36,
      envMapIntensity: 0.45,
    }),
  );

  const podGeo = reg(new THREE.BoxGeometry(0.95, 1.05, 3.2));
  const boosterFrameGeo = reg(buildBoosterFrameGeometry(hw));
  const wheelGeo = reg(new THREE.CylinderGeometry(0.42, 0.42, 0.45, lowDetail ? 10 : 14));
  const glowStripGeo = reg(new THREE.BoxGeometry(hw * 1.8, 0.1, 0.28));

  const clampMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x3c689c, roughness: 0.56, metalness: 0.06, envMapIntensity: 0.45 }),
  );
  const clampAccentMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xd4a93d, roughness: 0.54, metalness: 0.08, envMapIntensity: 0.45 }),
  );
  const footGeo = reg(new THREE.CylinderGeometry(1.15, 1.38, 0.28, lowDetail ? 10 : 16));

  const pierMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x6b94c7, roughness: 0.54, metalness: 0.05, envMapIntensity: 0.45 }),
  );
  const collarMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xf1f5f9, roughness: 0.48, metalness: 0.12, envMapIntensity: 0.48 }),
  );
  const foamRingMat = reg(
    new THREE.MeshBasicMaterial({
      color: 0xffffff,
      transparent: true,
      opacity: 0.62,
      depthWrite: false,
      side: THREE.DoubleSide,
    }),
  );
  const foamRingGeo = reg(new THREE.RingGeometry(0.42, 0.92, lowDetail ? 12 : 18));
  foamRingGeo.rotateX(-Math.PI / 2);
  const capGeo = reg(new THREE.CylinderGeometry(0.48, 0.32, 0.36, lowDetail ? 8 : 12));
  const pierColGeo = reg(new THREE.CylinderGeometry(0.24, 0.38, 1, lowDetail ? 6 : 8));

  const boosterPadTex = reg(createBoosterChevronTexture(maxAniso));
  const boosterPadMat = reg(
    new THREE.MeshBasicMaterial({
      map: boosterPadTex,
      transparent: true,
      opacity: 0.55,
      depthWrite: false,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      side: THREE.DoubleSide,
    }),
  );
  const boosterPadGeo = reg(new THREE.PlaneGeometry(hw * 1.72, 4.2));
  boosterPadGeo.rotateX(-Math.PI / 2);
  boosterPadGeo.rotateY(Math.PI);

  // Shared decal atlas for both jump takeoff lips and checkered finish banners (1 GPU texture bind)
  const decalAtlas = createTrackDecalAtlas(maxAniso);
  reg(decalAtlas.texture);

  const jumpLipMat = reg(
    new THREE.MeshStandardMaterial({
      map: decalAtlas.texture,
      roughness: 0.5,
      metalness: 0.06,
      envMapIntensity: 0.45,
      polygonOffset: true,
      polygonOffsetFactor: -2,
      side: THREE.DoubleSide,
    }),
  );
  const jumpLipGeo = reg(new THREE.PlaneGeometry(hw * 1.85, 1.35));
  applyAtlasRectToGeometry(jumpLipGeo, decalAtlas.jumpLipRect);
  jumpLipGeo.rotateX(-Math.PI / 2);
  jumpLipGeo.rotateY(Math.PI);

  const checkeredMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xffffff,
      map: decalAtlas.texture,
      roughness: 0.52,
      envMapIntensity: 0.45,
    }),
  );

  const jumpBeaconMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xdfb94a,
      emissive: 0xc26520,
      emissiveIntensity: 0.5,
      roughness: 0.45,
      envMapIntensity: 0.45,
    }),
  );
  const jumpBeaconGeo = reg(new THREE.BoxGeometry(0.16, 0.78, 0.2));

  const _whiteCol = new THREE.Color(0xffffff);
  const _trackCol = new THREE.Color();
  const _railCol = new THREE.Color();
  const _rimCol = new THREE.Color();
  let lastPaintedTrackHex = '#E87A3E';

  const setPlasticColorAndOpacity = (
    mat: THREE.Material,
    color: THREE.Color,
    opacity?: number,
    envScale?: number,
    fogColor?: THREE.Color,
    emissiveColor?: THREE.Color,
    emissiveIntensity?: number,
  ) => {
    if (mat instanceof THREE.ShaderMaterial) {
      if (mat.uniforms.uColor) mat.uniforms.uColor.value.copy(color);
      if (opacity !== undefined && mat.uniforms.uOpacity) mat.uniforms.uOpacity.value = opacity;
      if (fogColor && mat.uniforms.uFogColor) mat.uniforms.uFogColor.value.copy(fogColor);
    } else if (mat instanceof THREE.MeshStandardMaterial) {
      mat.color.copy(color);
      if (opacity !== undefined) mat.opacity = opacity;
      if (envScale !== undefined) mat.envMapIntensity = envScale;
      if (emissiveColor) {
        mat.emissive.copy(emissiveColor);
        mat.emissiveIntensity = emissiveIntensity ?? 0;
      }
    }
  };

  const applyVisuals = (params: TrackVisualParams) => {
    const normalizedHex = params.trackColorHex.toUpperCase();
    if (normalizedHex !== lastPaintedTrackHex) {
      lastPaintedTrackHex = normalizedHex;
      paintOrangeTrackTexture(trackTex, normalizedHex, lanes);
    }

    _trackCol.set(normalizedHex);
    _railCol.copy(_trackCol);
    _rimCol.copy(_trackCol);

    const clearTrackOp = Math.max(0.15, Math.min(0.85, params.trackOpacity));
    const clearLoopOp = Math.max(0.14, clearTrackOp * 0.82);
    const clearRailOp = Math.max(0.14, clearTrackOp * 0.68);
    const envOpaque = 0.25 + params.reflectionStrength * 0.4;
    const envClear = 0.3 + params.reflectionStrength * 0.45;

    // Deck materials use white tint so painted pure-white lane dividers stay crisp on any track hue
    setPlasticColorAndOpacity(trackOpaqueMat, _whiteCol, 1.0, envOpaque, params.fogColor);
    setPlasticColorAndOpacity(trackClearMat, _whiteCol, clearTrackOp, envClear, params.fogColor, _trackCol, 0.22);
    setPlasticColorAndOpacity(loopFloorOpaqueMat, _whiteCol, 1.0, envOpaque, params.fogColor);
    setPlasticColorAndOpacity(loopFloorClearMat, _whiteCol, clearLoopOp, envClear, params.fogColor, _trackCol, 0.2);
    setPlasticColorAndOpacity(railOpaqueMat, _railCol, 1.0, envOpaque, params.fogColor);
    setPlasticColorAndOpacity(railClearMat, _railCol, clearRailOp, envClear, params.fogColor, _railCol, 0.22);
    setPlasticColorAndOpacity(loopRailOpaqueMat, _railCol, 1.0, envOpaque, params.fogColor);
    setPlasticColorAndOpacity(loopRailClearMat, _railCol, clearRailOp, envClear, params.fogColor, _railCol, 0.2);
    railRimMat.color.copy(_rimCol);
    railRimMat.emissive.copy(_rimCol);
    railRimMat.emissiveIntensity = 0.12;
    railRimMat.envMapIntensity = envOpaque;
  };

  return {
    trackBumpTex,
    trackOpaqueMat,
    trackClearMat,
    loopFloorOpaqueMat,
    loopFloorClearMat,
    railOpaqueMat,
    railClearMat,
    loopRailOpaqueMat,
    loopRailClearMat,
    trackMat,
    loopFloorMat,
    railMat,
    loopRailMat,
    railRimMat,
    clipMat,
    clipGeo,
    boosterHousingMat,
    boosterTrimMat,
    rollerMat,
    boostGlowMat,
    podGeo,
    boosterFrameGeo,
    wheelGeo,
    glowStripGeo,
    clampMat,
    clampAccentMat,
    footGeo,
    pierMat,
    collarMat,
    foamRingMat,
    foamRingGeo,
    capGeo,
    pierColGeo,
    boosterPadTex,
    boosterPadMat,
    boosterPadGeo,
    jumpLipMat,
    jumpLipGeo,
    checkeredMat,
    checkeredUvRect: decalAtlas.checkeredRect,
    jumpBeaconMat,
    jumpBeaconGeo,
    applyVisuals,
    dispose: () => {
      for (const d of disposables) d.dispose();
    },
  };
}
