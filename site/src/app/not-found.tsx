import Link from "next/link"

import { Button } from "@/components/ui/button"
import { Lettering } from "@/components/ui/lettering"

export default function NotFound() {
  return (
    <div className="grid justify-items-start gap-4 py-10">
      <Lettering as="h1" size="lg">
        404
      </Lettering>
      <p className="prose-text">This page isn&apos;t in the notebook.</p>
      <Button asChild>
        <Link href="/">Back to the start</Link>
      </Button>
    </div>
  )
}
