import { randomBytes } from 'node:crypto'
import { createSocket, type RemoteInfo, type Socket } from 'node:dgram'
import { isIPv4 } from 'node:net'
import { networkInterfaces } from 'node:os'
import type { Inbound } from '../server/server.ts'
import { printable } from '../shared/paths.ts'

const GROUP = '239.255.42.91'
const PORT = 42673
const HEARTBEAT = 2500
const PEER_TTL = 11_000
const PACKET_LIMIT = 1300
const marker = 'invariant-lan-1'
const deviceId = /^[a-f0-9-]{36}$/
const clean = (value: unknown, length: number): value is string =>
  typeof value === 'string' && value.length > 0 && value.length <= length && printable(value) === value
const portNumber = (port: unknown): port is number => typeof port === 'number' && Number.isInteger(port) && port > 0 && port <= 65535

export interface NearbyDevice {
  id: string
  name: string
  device: string
  platform: 'macOS' | 'Windows' | 'Linux'
}

interface Peer extends NearbyDevice {
  address: string
  port: number
  seen: number
}

type Offer = Omit<Inbound, 'source'>

function bind(socket: Socket, port: number) {
  return new Promise<void>((resolve, reject) => {
    socket.once('error', reject)
    socket.bind(port, '0.0.0.0', () => {
      socket.off('error', reject)
      resolve()
    })
  })
}

function addresses() {
  return [...new Set(Object.values(networkInterfaces()).flatMap(entries =>
    (entries ?? []).filter(entry => entry.family === 'IPv4' && !entry.internal).map(entry => entry.address)))]
}

export class InvariantNearby {
  private readonly multicast = createSocket({ type: 'udp4', reuseAddr: true })
  private readonly messages = createSocket('udp4')
  private readonly peers = new Map<string, Peer>()
  private readonly memberships = new Set<string>()
  private readonly waiting = new Map<string, { peer: Peer; finish: (error?: Error) => void }>()
  private readonly self: NearbyDevice
  private readonly receive: (offer: Inbound) => void
  private readonly changed: () => void
  private timer?: NodeJS.Timeout

  constructor(
    self: NearbyDevice,
    receive: (offer: Inbound) => void,
    changed: () => void,
  ) {
    this.self = self
    this.receive = receive
    this.changed = changed
  }

  async start() {
    const port = Number(process.env.INVARIANT_DISCOVERY_PORT ?? PORT)
    if (!portNumber(port)) throw new Error('Invalid INVARIANT discovery port.')
    await bind(this.messages, 0)
    this.messages.on('error', () => {})
    await bind(this.multicast, port)
    this.multicast.on('error', () => {})
    this.multicast.setMulticastTTL(1)
    this.multicast.setMulticastLoopback(true)
    this.multicast.on('message', (bytes, remote) => this.presence(bytes, remote))
    this.messages.on('message', (bytes, remote) => this.message(bytes, remote))
    this.announce(port)
    this.timer = setInterval(() => this.announce(port), HEARTBEAT)
  }

  private announce(port: number) {
    let updated = false
    for (const [id, peer] of this.peers) {
      if (Date.now() - peer.seen > PEER_TTL) { this.peers.delete(id); updated = true }
    }
    if (updated) this.changed()
    const current = addresses()
    for (const address of this.memberships) {
      if (!current.includes(address)) {
        try { this.multicast.dropMembership(GROUP, address) } catch { /* interface is gone */ }
        this.memberships.delete(address)
      }
    }
    const bytes = JSON.stringify({ marker, type: 'presence', ...this.self, port: this.messages.address().port })
    for (const address of current) {
      try {
        if (!this.memberships.has(address)) {
          this.multicast.addMembership(GROUP, address)
          this.memberships.add(address)
        }
        this.multicast.setMulticastInterface(address)
        this.multicast.send(bytes, port, GROUP, () => {})
      } catch { /* an interface may disappear while its network is changing */ }
    }
  }

  private packet(bytes: Buffer): Record<string, unknown> | undefined {
    if (bytes.length > PACKET_LIMIT) return
    try {
      const value = JSON.parse(bytes.toString())
      if (value?.marker === marker) return value
    } catch { /* unrelated LAN traffic */ }
  }

  private presence(bytes: Buffer, remote: RemoteInfo) {
    const p = this.packet(bytes)
    if (!p || p.type !== 'presence' || typeof p.id !== 'string' || !deviceId.test(p.id) || p.id === this.self.id
      || !clean(p.name, 60) || !clean(p.device, 60) || !portNumber(p.port) || !isIPv4(remote.address)
      || (p.platform !== 'macOS' && p.platform !== 'Windows' && p.platform !== 'Linux')) return
    const old = this.peers.get(p.id)
    if (!old && this.peers.size >= 100) return
    this.peers.set(p.id, {
      id: p.id, name: p.name, device: p.device, platform: p.platform,
      port: p.port, address: remote.address, seen: Date.now(),
    })
    if (!old || old.address !== remote.address || old.port !== p.port || old.name !== p.name || old.device !== p.device) this.changed()
  }

  private message(bytes: Buffer, remote: RemoteInfo) {
    const p = this.packet(bytes)
    if (!p || p.to !== this.self.id || typeof p.from !== 'string'
      || typeof p.nonce !== 'string' || !/^[a-f0-9]{32}$/.test(p.nonce)) return
    if (p.type === 'ack') {
      const pending = this.waiting.get(p.nonce)
      if (pending?.peer.id === p.from && pending.peer.address === remote.address && pending.peer.port === remote.port) pending.finish()
      return
    }
    const sender = this.peers.get(p.from)
    const offer = p.offer as Offer | undefined
    if (p.type !== 'invite' || !sender || sender.address !== remote.address || sender.port !== remote.port
      || !offer || !clean(offer.project, 64) || !clean(offer.address, 64)
      || typeof offer.pin !== 'string' || !/^[\w-]{43}$/.test(offer.pin)
      || typeof offer.salt !== 'string' || !/^[a-f0-9]{32}$/.test(offer.salt)
      || typeof offer.mac !== 'string' || !/^[a-f0-9]{64}$/.test(offer.mac)) return
    const [host, rawPort, extra] = offer.address.split(':')
    if (host !== remote.address || extra !== undefined || !portNumber(Number(rawPort))) return
    this.receive({ ...offer, from: `${sender.name} (${sender.device})`, source: remote.address })
    this.messages.send(JSON.stringify({ marker, type: 'ack', from: this.self.id, to: p.from, nonce: p.nonce }),
      remote.port, remote.address, () => {})
  }

  list(): NearbyDevice[] {
    return [...this.peers.values()].map(({ id, name, device, platform }) => ({ id, name, device, platform }))
      .sort((a, b) => a.name.localeCompare(b.name) || a.device.localeCompare(b.device))
  }

  async invite(id: string, offer: (address: string) => Offer) {
    const peer = this.peers.get(id)
    if (!peer || Date.now() - peer.seen > PEER_TTL) throw new Error('This device is no longer visible on the local network.')
    const route = createSocket('udp4')
    const address = await new Promise<string>((resolve, reject) => {
      route.on('error', reject)
      route.connect(peer.port, peer.address, () => resolve(route.address().address))
    }).finally(() => route.close())
    const nonce = randomBytes(16).toString('hex')
    const data = JSON.stringify({ marker, type: 'invite', from: this.self.id, to: id, nonce, offer: offer(address) })
    await new Promise<void>((resolve, reject) => {
      const send = () => this.messages.send(data, peer.port, peer.address, () => {})
      const retry = setInterval(send, 700)
      const timeout = setTimeout(() => finish(new Error('The device did not confirm receipt. Try again or copy the invitation.')), 2500)
      const finish = (error?: Error) => {
        clearTimeout(timeout)
        clearInterval(retry)
        this.waiting.delete(nonce)
        if (error) reject(error)
        else resolve()
      }
      this.waiting.set(nonce, { peer, finish })
      send()
    })
  }

  close() {
    clearInterval(this.timer)
    for (const { finish } of this.waiting.values()) finish(new Error('Device discovery stopped.'))
    for (const socket of [this.multicast, this.messages]) {
      try { socket.close() } catch { /* socket never bound */ }
    }
  }
}
