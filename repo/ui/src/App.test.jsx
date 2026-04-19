import { render, screen, waitFor, fireEvent, cleanup } from '@testing-library/react';
import { describe, it, expect, beforeEach, afterEach } from 'vitest';
import App from './App';

beforeEach(() => {
  localStorage.clear();
});

afterEach(() => {
  cleanup();
  localStorage.clear();
});

// ─────────────────────────────────────────────────────────────────────────────
// Static structure
// ─────────────────────────────────────────────────────────────────────────────

describe('App static structure', () => {
  it('renders the MeridianOps Admin heading', () => {
    render(<App />);
    expect(screen.getByText('MeridianOps Admin')).toBeDefined();
  });

  it('renders Health, Login, and Dashboard navigation tabs', () => {
    render(<App />);
    expect(screen.getByText('Health')).toBeDefined();
    expect(screen.getByText('Login')).toBeDefined();
    expect(screen.getByText('Dashboard')).toBeDefined();
  });

  it('defaults to the Health tab on initial render', () => {
    render(<App />);
    expect(screen.getByText('Server Health')).toBeDefined();
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// HealthTab behaviour
// ─────────────────────────────────────────────────────────────────────────────

describe('HealthTab', () => {
  it('shows loading indicator before fetch resolves', () => {
    render(<App />);
    // useEffect fetch is in-flight; component shows loading state
    expect(screen.getByText('Loading...')).toBeDefined();
  });

  it('displays ok status when server responds', async () => {
    render(<App />);
    await waitFor(() => {
      const elements = screen.getAllByText(/ok/i);
      expect(elements.length).toBeGreaterThan(0);
    }, { timeout: 10000 });
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// LoginTab behaviour
// ─────────────────────────────────────────────────────────────────────────────

describe('LoginTab', () => {
  it('renders the Login form when Login tab is selected', () => {
    render(<App />);
    fireEvent.click(screen.getByText('Login'));
    expect(screen.getByPlaceholderText('Username')).toBeDefined();
    expect(screen.getByPlaceholderText('Password')).toBeDefined();
  });

  it('shows error message on failed login with wrong credentials', async () => {
    render(<App />);
    fireEvent.click(screen.getByText('Login'));
    fireEvent.change(screen.getByPlaceholderText('Username'), { target: { value: 'baduser' } });
    fireEvent.change(screen.getByPlaceholderText('Password'), { target: { value: 'wrongpass' } });
    fireEvent.submit(screen.getByPlaceholderText('Username').closest('form'));

    await waitFor(() => {
      expect(screen.queryByText(/Invalid username or password/i)).not.toBeNull();
    }, { timeout: 10000 });
  });

  it('navigates to Dashboard tab and stores token on successful login', async () => {
    render(<App />);
    fireEvent.click(screen.getByText('Login'));
    fireEvent.change(screen.getByPlaceholderText('Username'), { target: { value: 'admin' } });
    fireEvent.change(screen.getByPlaceholderText('Password'), { target: { value: 'Admin@12345!' } });
    fireEvent.submit(screen.getByPlaceholderText('Username').closest('form'));

    await waitFor(() => {
      // Dashboard heading appears after successful login
      expect(screen.getByRole('heading', { name: /Dashboard/i })).toBeDefined();
    }, { timeout: 10000 });

    expect(localStorage.getItem('token')).toBeTruthy();
  });
});

// ─────────────────────────────────────────────────────────────────────────────
// DashboardTab behaviour
// ─────────────────────────────────────────────────────────────────────────────

describe('DashboardTab', () => {
  it('shows "Please login first" message when accessing dashboard without a token', () => {
    render(<App />);
    fireEvent.click(screen.getByText('Dashboard'));
    const loginElements = screen.getAllByText(/login/i);
    expect(loginElements.length).toBeGreaterThan(0);
    const loginButton = loginElements.find(el => el.tagName === 'BUTTON' && el.textContent === 'login');
    expect(loginButton).toBeDefined();
  });

  it('shows stat cards with real data after successful login', async () => {
    render(<App />);
    fireEvent.click(screen.getByText('Login'));
    fireEvent.change(screen.getByPlaceholderText('Username'), { target: { value: 'admin' } });
    fireEvent.change(screen.getByPlaceholderText('Password'), { target: { value: 'Admin@12345!' } });
    fireEvent.submit(screen.getByPlaceholderText('Username').closest('form'));

    await waitFor(() => {
      expect(screen.getByText('Courses')).toBeDefined();
      expect(screen.getByText('Suppliers')).toBeDefined();
      expect(screen.getByText('Clock-ins')).toBeDefined();
    }, { timeout: 10000 });

    // All stat counts resolved — no more loading '...' placeholders
    await waitFor(() => {
      expect(screen.queryByText('...')).toBeNull();
    }, { timeout: 10000 });
  });
});
