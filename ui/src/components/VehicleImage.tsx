import { useState } from 'react';
import { CarFront } from 'lucide-react';

interface VehicleImageProps {
  src?: string;
  alt: string;
  className?: string;
}

/** Shows the vehicle photo; when it is missing or fails to load, draws the placeholder icon. */
export function VehicleImage({ src, alt, className }: VehicleImageProps) {
  const [failed, setFailed] = useState(false);
  if (!src || failed) return <CarFront className="ns-icon" aria-label={alt} role="img" />;
  return <img className={className} src={src} alt={alt} loading="lazy" onError={() => setFailed(true)} />;
}
