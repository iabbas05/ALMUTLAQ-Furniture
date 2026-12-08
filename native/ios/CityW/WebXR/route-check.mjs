import { decodeRoom } from './layout.mjs'
import assert from 'node:assert/strict'
const encode = value => '#room=' + Buffer.from(JSON.stringify(value)).toString('base64url')
const base = {version:1,width:4,depth:3,placements:[],models:{}}
assert.deepEqual(decodeRoom(encode(base)).route, [])
const route = [{x:-1,z:0},{x:1,z:1}]
assert.deepEqual(decodeRoom(encode({...base,route})).route, route)
assert.throws(() => decodeRoom(encode({...base,route:[{x:3,z:1}]})), /route/)
assert.throws(() => decodeRoom(encode({...base,route:Array(31).fill({x:0,z:0})})), /route/)
console.log('Room with and without route round-trips; invalid paths rejected.')
