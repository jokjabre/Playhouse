import * as THREE from 'three';
import { mergeGeometries } from 'three/addons/utils/BufferGeometryUtils.js';
import {
  applyAtlasRectToGeometry,
  type AtlasUvRect,
  createBoosterChevronTexture,
  createOrangeTrackTexture,
  createTrackBumpTexture,
  createTrackDecalAtlas,
} from '../textures';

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
  pylonMat: THREE.MeshStandardMaterial;
  pylonGeo: THREE.BufferGeometry;
  speedRingMat: THREE.MeshStandardMaterial;
  speedRingGeo: THREE.TorusGeometry;
  splitterMat: THREE.MeshStandardMaterial;
  splitterGeo: THREE.BufferGeometry;
  gateMat: THREE.MeshStandardMaterial;
  gateGeo: THREE.BufferGeometry;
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
        float spec = pow(max(dot(N, H), 0.0), 34.0) * 0.42;
        float fresnel = pow(1.0 - max(dot(N, V), 0.0), 2.6);

        vec3 lit = base * (ambient + diffuse) * vAoColor + vec3(1.0, 0.94, 0.84) * (spec + fresnel * uFresnelBoost);
        float fogFactor = smoothstep(uFogNear, uFogFar, vFogDepth);
        lit = mix(lit, uFogColor, fogFactor);
        float alpha = clamp(uOpacity + fresnel * uFresnelBoost * 0.55, 0.0, 1.0);
        gl_FragColor = vec4(lit, alpha);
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
  mat.customProgramCacheKey = () => `clear-polycarb-refract-${edgeOpacityBoost.toFixed(2)}`;
  mat.onBeforeCompile = (shader) => {
    shader.fragmentShader = shader.fragmentShader.replace(
      '#include <dithering_fragment>',
      `
      vec3 polyN = normalize(vNormal);
      vec3 polyV = normalize(vViewPosition);
      float ndotvPoly = abs(dot(polyN, polyV));
      float polyFresnel = pow(1.0 - ndotvPoly, 2.35);
      // Fake internal refraction tint: bends view ray slightly to sample coastal sky vs ocean bounce
      vec3 refractDir = refract(-polyV, polyN, 0.64);
      float skyMix = clamp(refractDir.y * 0.5 + 0.5, 0.0, 1.0);
      vec3 refractedTint = mix(vec3(0.16, 0.68, 0.84), vec3(0.86, 0.95, 1.0), skyMix);
      // Thick grazing edges absorb into richer molded tangerine-amber + catch crisp white sunlight rim
      vec3 edgeAmber = vec3(1.0, 0.44, 0.14) * polyFresnel * 0.42;
      vec3 rimSpec = vec3(1.0, 0.98, 0.94) * pow(polyFresnel, 1.8) * 0.28;
      gl_FragColor.rgb = mix(gl_FragColor.rgb, gl_FragColor.rgb * 0.88 + refractedTint * 0.24, (1.0 - polyFresnel) * 0.34);
      gl_FragColor.rgb += edgeAmber + rimSpec;
      gl_FragColor.a = clamp(gl_FragColor.a + polyFresnel * ${edgeOpacityBoost.toFixed(2)}, 0.0, 0.94);
      #include <dithering_fragment>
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
  mat.roughness = transparent ? 0.16 : 0.44;
  mat.envMapIntensity = transparent ? 0.82 : 0.58;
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
          roughness: 0.44,
          metalness: 0.03,
          envMapIntensity: 0.58,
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
          opacity: 0.44,
          side: THREE.DoubleSide,
          fresnelBoost: 0.34,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xffffff,
            map: trackTex,
            roughness: 0.16,
            metalness: 0.03,
            envMapIntensity: 0.82,
            vertexColors: true,
            transparent: true,
            opacity: 0.44,
            depthWrite: false,
            side: THREE.DoubleSide,
          }),
          0.32,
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
          fresnelBoost: 0.08,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xffffff,
          map: trackTex,
          roughness: 0.44,
          metalness: 0.03,
          envMapIntensity: 0.58,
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
          fresnelBoost: 0.32,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xffffff,
            map: trackTex,
            roughness: 0.16,
            metalness: 0.03,
            envMapIntensity: 0.82,
            vertexColors: true,
            transparent: true,
            opacity: 0.34,
            depthWrite: false,
            side: THREE.DoubleSide,
          }),
          0.28,
        ),
  );

  // Side guardrails / fences (FrontSide halves overdraw because inner & outer faces have outward normals)
  const railOpaqueMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xd66d38,
          transparent: false,
          opacity: 1.0,
          side: THREE.FrontSide,
          fresnelBoost: 0.06,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xd66d38,
          roughness: 0.44,
          metalness: 0.03,
          envMapIntensity: 0.58,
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
          colorHex: 0xd66d38,
          transparent: true,
          opacity: 0.26,
          side: THREE.FrontSide,
          fresnelBoost: 0.28,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xd66d38,
            roughness: 0.16,
            metalness: 0.03,
            envMapIntensity: 0.82,
            vertexColors: true,
            transparent: true,
            opacity: 0.26,
            depthWrite: false,
            side: THREE.FrontSide,
          }),
          0.24,
        ),
  );

  const loopRailOpaqueMat = reg(
    lowDetail
      ? createLightweightPlasticMaterial({
          colorHex: 0xdc7742,
          transparent: false,
          opacity: 1.0,
          side: THREE.FrontSide,
          fresnelBoost: 0.06,
        })
      : new THREE.MeshStandardMaterial({
          color: 0xdc7742,
          roughness: 0.44,
          metalness: 0.03,
          envMapIntensity: 0.58,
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
          colorHex: 0xdc7742,
          transparent: true,
          opacity: 0.26,
          side: THREE.FrontSide,
          fresnelBoost: 0.28,
        })
      : enhanceClearPolycarbonate(
          new THREE.MeshStandardMaterial({
            color: 0xdc7742,
            roughness: 0.16,
            metalness: 0.03,
            envMapIntensity: 0.82,
            vertexColors: true,
            transparent: true,
            opacity: 0.26,
            depthWrite: false,
            side: THREE.FrontSide,
          }),
          0.24,
        ),
  );

  const trackMat = transparentTrack ? trackClearMat : trackOpaqueMat;
  const loopFloorMat = transparentLoops ? loopFloorClearMat : loopFloorOpaqueMat;
  const railMat = transparentRails ? railClearMat : railOpaqueMat;
  const loopRailMat = transparentLoops || transparentRails ? loopRailClearMat : loopRailOpaqueMat;

  // Crisp opaque muted-orange top lip along both rail crests so track silhouette stays clean
  const railRimMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xc95e28,
      roughness: 0.38,
      metalness: 0.06,
      vertexColors: true,
      side: THREE.FrontSide,
    }),
  );

  const clipMat = reg(new THREE.MeshStandardMaterial({ color: 0x3d6da3, roughness: 0.48, metalness: 0.06 }));
  const clipGeo = reg(new THREE.BoxGeometry(hw * 2 + 0.36, 0.22, 0.56));

  const boosterHousingMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xd4a93d, roughness: 0.46, metalness: 0.08 }),
  );
  const boosterTrimMat = reg(
    new THREE.MeshStandardMaterial({ color: 0x1e2430, roughness: 0.58, metalness: 0.16 }),
  );
  const rollerMat = reg(new THREE.MeshStandardMaterial({ color: 0x3c83a6, roughness: 0.48, metalness: 0.12 }));
  const boostGlowMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0x7dd3fc,
      emissive: 0x0369a1,
      emissiveIntensity: 0.6,
      roughness: 0.28,
    }),
  );

  const podGeo = reg(new THREE.BoxGeometry(0.95, 1.05, 3.2));
  const boosterFrameGeo = reg(buildBoosterFrameGeometry(hw));
  const wheelGeo = reg(new THREE.CylinderGeometry(0.42, 0.42, 0.45, lowDetail ? 10 : 14));
  const glowStripGeo = reg(new THREE.BoxGeometry(hw * 1.8, 0.1, 0.28));

  const clampMat = reg(new THREE.MeshStandardMaterial({ color: 0x3c689c, roughness: 0.46, metalness: 0.08 }));
  const clampAccentMat = reg(
    new THREE.MeshStandardMaterial({ color: 0xd4a93d, roughness: 0.46, metalness: 0.1 }),
  );
  const footGeo = reg(new THREE.CylinderGeometry(1.15, 1.38, 0.28, lowDetail ? 10 : 16));

  const pierMat = reg(new THREE.MeshStandardMaterial({ color: 0x4d7fb3, roughness: 0.48, metalness: 0.08 }));
  const collarMat = reg(new THREE.MeshStandardMaterial({ color: 0xe2e8f0, roughness: 0.32, metalness: 0.22 }));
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
      roughness: 0.35,
      metalness: 0.08,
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
      roughness: 0.35,
    }),
  );

  const jumpBeaconMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xdfb94a,
      emissive: 0xc26520,
      emissiveIntensity: 0.5,
      roughness: 0.35,
    }),
  );
  const jumpBeaconGeo = reg(new THREE.BoxGeometry(0.16, 0.78, 0.2));

  // Track obstacle shared geometries & materials (1 InstancedMesh draw call per kind per chunk)
  const pylonMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xf97316,
      emissive: 0x7c2d12,
      emissiveIntensity: 0.25,
      roughness: 0.36,
      metalness: 0.08,
    }),
  );
  const pylonBase = new THREE.CylinderGeometry(0.24, 0.28, 0.08, lowDetail ? 8 : 12);
  pylonBase.translate(0, 0.04, 0);
  const pylonCone = new THREE.ConeGeometry(0.19, 0.68, lowDetail ? 8 : 12);
  pylonCone.translate(0, 0.42, 0);
  const pylonGeo = reg(mergeGeometries([pylonBase.toNonIndexed(), pylonCone.toNonIndexed()], false)!);
  pylonBase.dispose();
  pylonCone.dispose();

  const speedRingMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0x38bdf8,
      emissive: 0x0ea5e9,
      emissiveIntensity: 1.35,
      roughness: 0.18,
      metalness: 0.32,
    }),
  );
  const speedRingGeo = reg(new THREE.TorusGeometry(1.0, 0.085, lowDetail ? 6 : 10, lowDetail ? 16 : 26, Math.PI));

  const splitterMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xfacc15,
      emissive: 0x854d0e,
      emissiveIntensity: 0.32,
      roughness: 0.34,
      metalness: 0.16,
    }),
  );
  const splitterShape = new THREE.Shape();
  splitterShape.moveTo(0, 0.92);
  splitterShape.lineTo(0.32, -0.78);
  splitterShape.lineTo(-0.32, -0.78);
  splitterShape.closePath();
  const splitterGeo = reg(
    new THREE.ExtrudeGeometry(splitterShape, {
      depth: 0.36,
      bevelEnabled: true,
      bevelThickness: 0.04,
      bevelSize: 0.03,
      bevelSegments: lowDetail ? 1 : 2,
    }),
  );
  splitterGeo.rotateX(Math.PI / 2);
  splitterGeo.translate(0, 0.4, 0);
  splitterGeo.computeVertexNormals();

  const gateMat = reg(
    new THREE.MeshStandardMaterial({
      color: 0xf43f5e,
      emissive: 0xbe123c,
      emissiveIntensity: 0.65,
      roughness: 0.28,
      metalness: 0.22,
    }),
  );
  const gatePost = new THREE.CylinderGeometry(0.18, 0.22, 0.92, lowDetail ? 8 : 14);
  gatePost.translate(0, 0.46, 0);
  const gateCap = new THREE.SphereGeometry(0.2, lowDetail ? 8 : 12, lowDetail ? 6 : 10);
  gateCap.translate(0, 0.94, 0);
  const gateGeo = reg(mergeGeometries([gatePost.toNonIndexed(), gateCap.toNonIndexed()], false)!);
  gatePost.dispose();
  gateCap.dispose();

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
    pylonMat,
    pylonGeo,
    speedRingMat,
    speedRingGeo,
    splitterMat,
    splitterGeo,
    gateMat,
    gateGeo,
    dispose: () => {
      for (const d of disposables) d.dispose();
    },
  };
}
