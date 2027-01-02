import { render, screen } from '@testing-library/react';
import userEvent from '@testing-library/user-event';
import { describe, expect, it } from 'vitest';

import { cn } from '@/lib/utils';

function SampleButton({ label }: { label: string }) {
  return (
    <button className={cn('px-2', 'px-4')} type="button">
      {label}
    </button>
  );
}

describe('test harness', () => {
  it('renders React components with Testing Library and path aliases', async () => {
    expect.assertions(1);

    const user = userEvent.setup();
    render(<SampleButton label="Continue" />);
    const button = screen.getByRole('button', { name: 'Continue' });
    await user.click(button);

    expect(button).toBeInTheDocument();
  });
});
