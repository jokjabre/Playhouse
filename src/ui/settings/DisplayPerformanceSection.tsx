import type { ReactNode } from 'react';
import type { GraphicsProfileSource, GraphicsQuality, GraphicsTier } from '../../types';
import { GraphicsQualityControl } from '../controls/GraphicsQualityControl';

export interface DisplayPerformanceSectionProps {
  graphicsTier: GraphicsTier;
  graphicsSource: GraphicsProfileSource;
  onSelectGraphicsQuality: (quality: GraphicsQuality) => void;
  onAutoDetectGraphicsQuality: () => void;
  diagnosticsSlot?: ReactNode;
}

export function DisplayPerformanceSection({
  graphicsTier,
  graphicsSource,
  onSelectGraphicsQuality,
  onAutoDetectGraphicsQuality,
  diagnosticsSlot,
}: DisplayPerformanceSectionProps) {
  return (
    <div className="space-y-4">
      <div className="space-y-0.5">
        <h3 className="text-sm font-display font-bold text-white">Display &amp; Performance</h3>
        <p className="text-[11px] text-slate-400">
          Device-local graphics quality and runtime performance diagnostics.
        </p>
      </div>

      <GraphicsQualityControl
        activeTier={graphicsTier}
        source={graphicsSource}
        onSelectQuality={onSelectGraphicsQuality}
        onAutoDetect={onAutoDetectGraphicsQuality}
      />

      {diagnosticsSlot}
    </div>
  );
}
