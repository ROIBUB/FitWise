const jwt = require('jsonwebtoken');
const UsersModel = require('../../models/users.model');

const SECRET = process.env.JWT_SECRET;
if (!SECRET) throw new Error('JWT_SECRET is not set');

const signToken = (userId) =>
    jwt.sign({ sub: String(userId) }, SECRET, { algorithm: 'HS256', expiresIn: '7d' });

// Returns the current user behind a token (role is read from the DB), or null.
const getTokenUser = async (token) => {
    let payload;
    try {
        payload = jwt.verify(token, SECRET, { algorithms: ['HS256'] });
    } catch {
        return null;
    }
    return UsersModel.getById(Number(payload.sub));
};

const unauthorized = (res) => res.status(401).json({
    success: false,
    data: null,
    error: { code: 'UNAUTHORIZED', message: 'Authentication required', details: {} }
});

// Overwrites the client-supplied identity headers with the verified identity.
const authenticate = async (req, res, next) => {
    const [scheme, token] = (req.headers.authorization || '').split(' ');
    if (scheme !== 'Bearer' || !token) return unauthorized(res);

    const user = await getTokenUser(token);
    if (!user) return unauthorized(res);

    req.headers['userid']      = String(user.userid);
    req.headers['x-user-id']   = String(user.userid);
    req.headers['x-user-role'] = user.userRole;
    next();
};

module.exports = { authenticate, signToken, getTokenUser };
